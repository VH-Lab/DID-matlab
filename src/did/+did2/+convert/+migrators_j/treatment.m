function v2Body = treatment(preBody)
%TREATMENT Brainstorm-J migrator: did_v1 treatment -> a `manipulation` whose
%   value kind is the one the treatment's term states for its number (+ the
%   shared session anchor); otherwise the v1 document carried whole.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%   ONE CORRECT READING (Decided by Jess Haley, 2026-10-26 [one correct
%   reading], [dataset audit batch 1 and 2] (4), did-schema
%   V_eta_go_forward_class_audit.md): a treatment is placed only where the v1
%   document states its reading by itself:
%
%       a term that states its number's kind (termNumberKind; e.g.
%           EMPTY:0000199, a duration in hours) -> a manipulation of that
%           value kind, valued by the number;
%       an eye-opening term (did2.convert.eyeOpeningTerm; [eye opening is
%           timed], Jess Haley, 2026-12-16) -> natural: a term `observation`
%           of the subject; premature: a term `manipulation` of it; a number
%           and a `manipulation_id` link held in the migration report as
%           carried fields (carry-220, carry-221);
%       a ChEBI substance node -> routed by its recorded location
%           (jTreatmentRoute, [treatment routes by location]); a v1 treatment
%           records none, so it is carried (needs_mapping, carry-023,
%           [one-reading quick answers]).
%
%   A CURIE-shaped string_value is not read as the location (code audit batch
%   1 (C4), Jess Haley, 2026-11-26): a ChEBI substance or a term-stated
%   number with one is carried whole as v1, needs_mapping (the register has no
%   row for it yet). Until then it was the site (the Dab "Target Location"
%   idiom): a dose about the site's region part, or a site observation.
%
%   Everything else -- a treatment whose temperature, substance or procedure
%   reading would be chosen from words in its label -- is returned UNCHANGED,
%   carried whole as v1 with a `carried_as_v1` note beginning `needs_mapping:`
%   that names the v2 homes and what decides between them.
%
%   numeric_value: NEVER an amount (Jess Haley, 2026-10-21, "yes"). Without a
%   term that states its kind, the number is an unlabelled condition ('numeric
%   value') and a `treatment_number_unlabelled` report note. The anchor is the
%   recorded administration onset when there is one, else the session
%   (jTreatmentAnchor; Jess Haley, 2026-10-21, "a").
%
%   Substance rows whose dose amounts cannot all be placed are also
%   carried whole as v1 ([generic stage is lossless], [partly placed is
%   carried as v1], Jess Haley, 2026-10-25).
%
%   READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
%   [migrators read raw v1]): v1_to_v2 hands this migrator the document exactly
%   as v1 wrote it, with no universalRenames (identity through jRawBody /
%   did2.convert.v1read.readBase; a carry is the untouched v1 source). Block
%   fields are read in the v1 spelling first and the universalRenames spelling
%   second (a body written while the deleted rename pass ran). Every v1 field (NDI treatment.json +
%   base.json at the locked NDI-matlab `main`, 3cb19a8, as
%   +NDIMaker/treatmentMaker writes it) and where it goes;
%   did2.convert.roundtrip.treatment rebuilds the v1 document and
%   testRawV1RoundTripTreatment compares the two:
%
%     base.id / session_id / datestamp -> the manipulation's id / session edge /
%                                 creation_timestamp; base.name (writers: '')
%                                 is not written (#73 item 54)
%     depends_on subject_id    -> the statement's entity_id
%     depends_on manipulation_id -> a non-empty one (table2treatment's group
%                                 link) carries the treatment whole as v1,
%                                 needs_mapping ([treatment groups are a
%                                 dataset decision], Jess Haley, 2026-10-27)
%     depends_on protocol_id   -> NOT READ: empty in every writer
%     treatment.ontologyName, name -> statement.variable (registry term)
%     treatment.numeric_value  -> the value (termNumberKind) or the `numeric
%                                 value` condition
%     treatment.string_value   -> notes; a CURIE carries the document

arguments
    preBody (1,1) struct
end

body = jRawBody(preBody, 'treatment');
v2Body = convertTreatment(body);
if isscalar(v2Body) && isequaln(v2Body{1}, body)
    v2Body = {preBody};   % a carry is the untouched v1 source
end
end

function v2Body = convertTreatment(preBody)
if ~isfield(preBody, 'treatment') || ~isstruct(preBody.treatment)
    error('did2:convert:missingBlock', ...
        'treatment body is missing the treatment property block.');
end
block = preBody.treatment;

% [treatment groups are a dataset decision] (Decided by Jess Haley, 2026-10-27,
% did-schema V_eta_go_forward_class_audit.md): "a v1 `treatment` with a
% `manipulation_id` link is carried whole as v1, `needs_mapping`, for each
% dataset's import to decide what its groups mean; treatments without the link
% convert as usual". The link is the one table2treatment writes (NDI-matlab
% main +database/+metadata/table2treatment.m: the group is the number the lab
% typed in its `group` column, and only the link to the group's first row is
% stored). The register row is carry-108.
groupLink = did2.convert.v1read.readDependsOn(preBody, 'Name', '^manipulation_id$');
groupId = '';
if ~isempty(groupLink) && ~isempty(groupLink(1).document_id)
    groupId = char(groupLink(1).document_id);
end
% [eye opening is timed] (Decided by Jess Haley, 2026-12-16): an eye-opening
% treatment migrates, its group link included (eyeOpening, below)
[eyeNode, eyeKind] = did2.convert.eyeOpeningTerm( ...
    jGetCharAny(block, {'ontologyName', 'ontology_name'}));
if ~isempty(groupId) && isempty(eyeKind)
    % carry-register: carry-108
    v2Body = carryAsV1(preBody, sprintf(['[carry-108] needs_mapping: its manipulation_id ' ...
        'links it to treatment group %s; the dataset''s import decides what the ' ...
        'group means ([treatment groups are a dataset decision])'], ...
        char(groupLink(1).document_id)));
    return;
end

% NDI's template and writers (treatmentMaker, table2treatment, +haley,
% +dabrowska) spell the node `ontologyName`; `ontology_name` is the spelling of
% a body that went through the deleted rename pass (universalRenames).
node     = jGetCharAny(block, {'ontologyName', 'ontology_name'});
label    = jGetChar(block, 'name');
strValue = jGetChar(block, 'string_value');
numValue = [];
if isfield(block, 'numeric_value'); numValue = block.numeric_value; end

variable = jOntologyTerm(node, label);

% [generic stage is lossless] and [partly placed is carried as v1] (Jess Haley,
% 2026-10-25, did-schema V_eta_go_forward_class_audit.md): each refusal below
% returns the v1 document UNCHANGED (carried whole as v1, noted
% `carried_as_v1`) instead of rewriting or quarantining it.
% [one-reading quick answers] (Q4) (Decided by Jess Haley, 2026-10-26): the
% name is kept unchanged as the variable's name -- the "Target Location" suffix
% is no longer stripped (it was, and then such a row was carried).
%
% --- a CURIE-shaped string_value is NOT read as the treatment's location
% (code audit batch 1 (C4), Jess Haley, 2026-11-26, under [one correct
% reading], did-schema did_v2_go_forward_class_audit.md): the generic
% migration stops guessing meaning from loose types. Until then any
% CURIE-shaped `string_value` was taken as the site the treatment was given
% at (the Dab "Target Location" idiom), and the substance was routed by it
% (a dose at a body site, an immersion in the bath); but a term in
% `string_value` may as well be what was given or a value of the treatment
% (a food restriction's food, NCBITaxon:562). A treatment with one is carried
% whole as v1 wherever it would have been read (below): a ChEBI substance,
% and a term that states its number's kind (whose branch dropped the term).
curieValue = looksLikeCURIE(strValue);
notesText = strValue;

% --- no label-word list (Decided by Jess Haley, 2026-11-03 [treatment word
% list deleted], did-schema did_v2_go_forward_class_audit.md): the rows the
% list recognised by their words ("date of birth", "non-survival experiment
% time", "experiment time", vhlab's) are not singled out; they reach the
% generic fallback below and are carried as v1 under carry-022.

% --- branch dispatch into strict-J leaves (first match wins) -----------
[anchor, anchorWhy] = jTreatmentAnchor(preBody, block);   % the recorded onset, else the session
if ~isempty(anchorWhy)
    % the time model (did-schema #306): a time it does not yet decide
    % ([Babu treatment times wait for the Babu import], Jess Haley,
    % 2026-12-02): carried whole as v1 (jTreatmentAnchor); today's schema
    % sets no reason here
    % carry-register: carry-193 ([durations and text offsets carried as v1 until their import], Jess Haley 2026-12-02; on the time model's schema only)
    did2.convert.reportNote('carried_as_v1', char(preBody.document_class.class_name), ...
        char(did2.document.idOf(preBody)), regexprep(anchorWhy, '^\[time model\]', '[carry-193]'));
    v2Body = {preBody};
    return;
end

% --- an eye opening ([eye opening is timed], Jess Haley, 2026-12-16) ------
if ~isempty(eyeKind)
    if curieValue
        % carry-register: carry-176
        v2Body = carryAsV1(preBody, curieCarryWhy(strValue));
        return;
    end
    v2Body = eyeOpening(preBody, eyeNode, eyeKind, label, numValue, notesText, ...
        groupId, anchor);
    return;
end

% --- numeric_value is NEVER an amount (Jess Haley, 2026-10-21, "yes"): it is
% the value the treatment's TERM says it is. A term that says what kind of
% number it carries (termNumberKind) makes the statement that kind of value;
% otherwise the number is kept, unlabelled, as a condition on the statement
% and the migration report notes it (`treatment_number_unlabelled`).
hasNumber = ~isempty(numValue) && isnumeric(numValue);
[kind, unit] = termNumberKind(node, label);
if ~isempty(kind) && curieValue
    % carry-register: carry-176
    v2Body = carryAsV1(preBody, curieCarryWhy(strValue));
    return;
end
if ~isempty(kind)
    v = [];
    gaps = struct('field', {}, 'reason', {});
    if hasNumber
        % a number that is not finite has no canonical: a gap in the
        % migration report ([canonical absent only as needs info], Jess
        % Haley, 2026-10-30)
        [v, gaps] = jQuantity(kind, double(numValue(1)), unit);
    end
    manip = {jStatement(preBody, 'manipulation', jSubjectOf(preBody), variable, ...
        v, 'TimeReferenceIds', {did2.document.idOf(anchor)}, 'Notes', notesText, ...
        'Id', char(did2.document.idOf(preBody)), 'ValueKind', kind, 'Gaps', gaps)};
    for g = 1:numel(gaps)
        did2.convert.reportNote('gap', 'treatment', char(did2.document.idOf(preBody)), ...
            gaps(g).field);
    end
    v2Body = [manip, {anchor}];
    return;
end
numberCondition = [];
if hasNumber && isfinite(double(numValue(1)))
    numberCondition = did2.build.condition(jLabel('numeric value'), ...
        'Value', double(numValue(1)));
end

% --- ONE CORRECT READING (Decided by Jess Haley, 2026-10-26 [one correct
% reading] and [dataset audit batch 1 and 2] (4), did-schema
% V_eta_go_forward_class_audit.md): "`treatment` rows whose kind, direction or
% unit is chosen from label words carry as v1 with `needs_mapping` rows instead
% of a guessed reading". The temperature, substance and procedure word lists
% that routed a treatment by its label are gone (a "cold-water swim" number is
% not a temperature; "natural eye opening" is no act of the experimenter). What
% stays is what the document states by itself: a term that states its number's
% kind (termNumberKind, above), and a ChEBI substance node, routed by its
% recorded location ([treatment routes by location], jTreatmentRoute).
if startsWith(lower(node), 'chebi:') && curieValue
    % carry-register: carry-176
    v2Body = carryAsV1(preBody, curieCarryWhy(strValue));
    return;
elseif startsWith(lower(node), 'chebi:')
    [manip, unplaced] = makeSubstanceManipulation(preBody, variable, notesText, ...
        numberCondition, did2.document.idOf(anchor));
    if ~isempty(unplaced)
        % carry-register: carry-023 carry-024 carry-070 carry-071 via
        % private/jTreatmentBodies.m
        v2Body = carryAsV1(preBody, jCarryWhy(unplaced));
        return;
    end
else
    % carry-register: carry-022
    v2Body = carryAsV1(preBody, ['[carry-022] needs_mapping: manipulation (dose | exposure | ' ...
        'temperature | term) or observation; decided by the treatment''s meaning ' ...
        'in its dataset']);
    return;
end

if ~isempty(numberCondition)
    did2.convert.reportNote('treatment_number_unlabelled', ...
        char(preBody.document_class.class_name), char(did2.document.idOf(preBody)), ...
        sprintf('%s: %s', label, num2str(double(numValue(1)), 17)));
end

% --- shared anchor; wire onto the manipulation -------------------------
v2Body = [manip, {anchor}];
end

% ===================== leaf builders =======================================
% Each returns a CELL of documents, the manipulation FIRST, and takes the
% anchor's id: did-schema #88 builds the whole statement at once (did2.build),
% so the time reference is made before it.

function [docs, unplaced] = makeSubstanceManipulation(preBody, variable, notesText, numberCondition, anchorId)
% A delivered substance, routed by its recorded location (jTreatmentRoute,
% Jess Haley, 2026-10-21): the bath -> an immersion (a `manipulation` valued
% by its formulation through `value_id`); any other site -> a dose; no site
% -> carried (carry-023, [one-reading quick answers] (Q1)). A v1 `treatment`
% has no location field, and since 2026-11-26 a CURIE-shaped string_value is
% not read as one (code audit batch 1 (C4); the caller carries such a
% treatment), so a substance row here has no recorded location and
% jTreatmentBodies carries it. `numeric_value` is NEVER read as an amount
% (Jess Haley, 2026-10-21, "yes"); an unlabelled number rides as
% NUMBERCONDITION.
chem = struct('substance', variable, 'source_value', [], 'source_unit', '');
[docs, ~, unplaced] = jTreatmentBodies(preBody, variable, chem, [], anchorId, ...
    'Notes', notesText, 'Conditions', numberCondition);
end

function docs = eyeOpening(preBody, eyeNode, eyeKind, label, numValue, notesText, groupId, anchor)
% [eye opening is timed] (Decided by Jess Haley, 2026-12-16, did-schema
% did_v2_go_forward_class_audit.md): "a natural eye opening is a timed
% observation of the animal; a premature eye opening is a timed manipulation
% of the animal; a premature eye opening's unexplained number is carried as
% needs_mapping for a dataset import to name, and the document itself
% migrates; the four terms are registered and the old ids read as their new
% ones" (did2.convert.eyeOpeningTerm). The statement is about the treatment's
% subject, on the treatment's anchor (jTreatmentAnchor: the recorded onset,
% else the session), and keeps the v1 id. Its term is both the variable and
% the term value, as a stimulator manipulation's is (resolveEpochProbemap
% mkManipulation).
%
% A number (a finite numeric_value; the premature ones' 25, which the document
% does not explain) is not written into the statement: the treatment's
% `numeric_value` is held in the run's migration report as a carried field
% (carry-220). A `manipulation_id` group link (table2treatment's group,
% [treatment groups are a dataset decision]) is held there too (carry-221):
% what the lab's group means stays the dataset's to say.
docId = char(did2.document.idOf(preBody));
term = jOntologyTerm(eyeNode, label);
direction = 'observation';
if strcmp(eyeKind, 'premature')
    direction = 'manipulation';
end
docs = {jStatement(preBody, direction, jSubjectOf(preBody), term, term, ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, 'Notes', notesText, ...
    'Id', docId, 'ValueKind', 'term'), anchor};
did2.convert.migrationReport('placedField', docId, 'treatment.numeric_value');
did2.convert.migrationReport('placedField', docId, 'depends_on manipulation_id');
if ~isempty(numValue) && isnumeric(numValue) && isfinite(double(numValue(1)))
    % carry-register: carry-220
    did2.convert.migrationReport('carriedField', docId, 'treatment', ...
        'treatment.numeric_value', double(numValue(1)), '[carry-220]', ...
        sprintf(['needs_mapping: the %s eye opening states the number %s, which ' ...
        'the document does not explain; a dataset import names it ([eye opening ' ...
        'is timed])'], eyeKind, num2str(double(numValue(1)), 17)));
end
if ~isempty(groupId)
    % carry-register: carry-221
    did2.convert.migrationReport('carriedField', docId, 'treatment', ...
        'depends_on manipulation_id', groupId, '[carry-221]', ...
        ['needs_mapping: its manipulation_id links it to treatment group ' groupId ...
        '; the dataset''s import decides what the group means ([treatment ' ...
        'groups are a dataset decision])']);
end
end

function why = curieCarryWhy(strValue)
% the note of a treatment carried because its string_value is a term (code
% audit batch 1 (C4)): what the term is -- the site, the substance or food
% given, a value -- is the dataset's to say
why = sprintf(['[carry-176] needs_mapping: its string_value %s is a term, which may be ' ...
    'where the treatment was given, what was given or a value of it; decided ' ...
    'by the dataset (a CURIE-shaped string_value is not read as a location)'], ...
    char(strValue));
end

function [kind, unit] = termNumberKind(node, label)
% The kind of number a treatment TERM says its numeric_value is, and the unit
% it is given in ('' / '' when the term does not say). Decided by Jess Haley,
% 2026-10-26 [term-stated unit is generic] (did-schema
% V_eta_go_forward_class_audit.md), superseding [termNumberKind is
% per-dataset]: "the unit is stated on the term's row in the term registry
% (not in migrator code), and a migrator reads it from there" -- the row's
% `number_unit` (e.g. EMPTY:0000199 -> om:hour). The kind is the unit's
% (jSourceUnit); a unit whose kind is not known states nothing here.
kind = '';
unit = '';
e = [];
try
    ix = did2.schema.termIndex();
catch
    return;
end
if ~isstruct(ix) || ~ix.present; return; end
if ~isempty(node)
    try
        k = did2.schema.curieKey(node);
        if isKey(ix.byNode, k); e = ix.byNode(k); end
    catch
    end
end
if isempty(e) && ~isempty(label)
    % a label several registered terms share is refused, not read as one of
    % them ([one name per term, per value list], Jess Haley, 2026-12-31)
    e = did2.schema.termByName(ix, label);
end
if isempty(e) || ~isfield(e, 'number_unit') || isempty(e.number_unit); return; end
[~, ~, unitKind] = jSourceUnit(e.number_unit.name);
if isempty(unitKind); return; end
kind = unitKind;
unit = e.number_unit.name;
end

function v2Body = carryAsV1(preBody, why)
%CARRYASV1 The v1 treatment, unchanged, as the generic stage's output ([generic
%   stage is lossless], [partly placed is carried as v1], Jess Haley,
%   2026-10-25), noted with WHY.
% carry-register: forwarded (each caller's marker names the row its WHY cites)
did2.convert.reportNote('carried_as_v1', char(preBody.document_class.class_name), ...
    char(did2.document.idOf(preBody)), why);
v2Body = {preBody};
end

function tf = looksLikeCURIE(s)
tf = ~isempty(s) && ~isempty(regexp(char(s), '^[A-Za-z][A-Za-z0-9_]*:[^\s:]+$', 'once'));
end

