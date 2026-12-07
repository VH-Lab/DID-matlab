function bodies = jModelFit(preBody, blk, inputEdges)
%JMODELFIT Carry a v1 curve fit (`fitcurve`, `vmspikefit`) whole as v1, with
%   one `carried_as_v1` note saying why.
%
%   BODIES = jModelFit(PREBODY, BLK, INPUTEDGES) returns {PREBODY}. BLK is the
%   v1 fit block (its fit_name and fit_equation are quoted in the note);
%   INPUTEDGES the v1 edge names that lead to the fit's input, followed when the
%   fit names no subject of its own.
%
%   CARRIES EVERY FIT whole as v1, for one of two reasons, checked in this
%   order:
%     1. the document has no subject, its own or its input's (decided: "no
%        subject -> refused"; [a fit is about its input's subject]): carry-136
%        (fitcurve) / carry-137 (vmspikefit), as before;
%     2. no table of [free-text fits by a table per fit] (Decided by Jess
%        Haley, 2026-12-04, did-schema did_v2_go_forward_class_audit.md) maps
%        its fit type yet, and none exists: carry-199 (fitcurve, Decided by
%        Jess Haley, 2026-12-05 [fitcurve carried until its table]) /
%        carry-200 (vmspikefit, [free-text fits by a table per fit]), kind
%        `needs_mapping`. Built for did-schema #478. The note quotes the fit's
%        `fit_name` and `fit_equation` (Decided by Jess Haley, 2026-12-07 [fit
%        carry note quotes name and equation]).
%
%   THE CONVERSION IS DELETED. The `model_fit` calculation this function used
%   to write (coefficients named by labels, no `symbol`) was unreached once
%   every fit was carried, and is deleted (Decided by Jess Haley, 2026-12-07
%   [unused fit conversion deleted], did-schema
%   did_v2_go_forward_class_audit.md); git keeps it. When a fit-type table
%   arrives, the conversion is written with terms.

bodies = {preBody};
subjectId = jSubjectOf(preBody, {'element_id', 'subject_id'});
reason = '';
if isempty(subjectId)
    % [a fit is about its input's subject] (Decided by Jess Haley, 2026-11-10):
    % a fit with no element_id or subject_id of its own is about what its input
    % is about. v1_to_v2 indexed the batch (did2.convert.fitInputSubjects),
    % which follows INPUTEDGES to that document and takes its subject; never
    % the session.
    [subjectId, reason] = did2.convert.fitInputSubjects('get', preBody, inputEdges);
end
if isempty(subjectId)
    % [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once
    % no v1 document passes through under it, so this document, refused on
    % purpose, is carried whole as v1 with a note ([passthrough stays v1], Jess
    % Haley, 2026-10-24) instead of passing through silently. Register rows
    % carry-136 (fitcurve) and carry-137 (vmspikefit) cover it, narrowed by [a
    % fit is about its input's subject] to a fit whose input chain names none.
    stamp = did2.convert.v1read.readStamp(preBody);
    tag = '[carry-136]';
    if strcmp(stamp.class_name, 'vmspikefit'); tag = '[carry-137]'; end
    % carry-register: carry-136 carry-137
    did2.convert.reportNote('carried_as_v1', stamp.class_name, jCarryId(preBody), ...
        [tag ' awaiting_home: no element_id or subject_id, so no calculation subject: ' ...
        'its input names none (' reason ') ([a fit is about its input''s subject])']);
    return;
end

% NO TABLE MAPS A FIT TYPE YET, SO THE FIT IS CARRIED. Decided by Jess Haley,
% 2026-12-04 [free-text fits by a table per fit] (did-schema
% did_v2_go_forward_class_audit.md): "a free-text model fit is mapped by a table
% keyed by fit type, symbol to registered term ...; a fit outside the table
% (every `vmspikefit` until a writer is found) is carried as v1 and counted";
% and 2026-12-05 [fitcurve carried until its table]: "until [free-text fits by
% a table per fit]'s table maps a fit type, a v1 `fitcurve` is carried whole as
% v1 and counted". No table exists yet, so every fit that has a subject is
% carried here: register rows carry-199 (fitcurve) and carry-200 (vmspikefit),
% kind `needs_mapping`. The source goes on untouched (nothing is lost) and the
% carried_as_v1 note is the count; DETAIL names the fit's v1 name and equation
% so the fit types a table must map can be seen. The no-subject carry above
% (carry-136 / carry-137) is checked first, as before.
stamp = did2.convert.v1read.readStamp(preBody);
tag = '[carry-199]';
decision = '[fitcurve carried until its table]';
if strcmp(stamp.class_name, 'vmspikefit')
    tag = '[carry-200]';
    decision = '[free-text fits by a table per fit]';
end
% carry-register: carry-199 carry-200
did2.convert.reportNote('carried_as_v1', stamp.class_name, jCarryId(preBody), ...
    sprintf(['%s needs_mapping: no table of [free-text fits by a table per fit] ' ...
    'maps this fit type yet (fit_name ''%s'', fit_equation ''%s'') (%s)'], ...
    tag, charOf(blk, 'fit_name'), charOf(blk, 'fit_equation'), decision));
end

function s = charOf(b, name)
s = '';
if isstruct(b) && isfield(b, name)
    x = b.(name);
    if ischar(x); s = strtrim(x); elseif isstring(x) && isscalar(x); s = strtrim(char(x)); end
end
end
