function [v1, spec] = treatment(bodies)
%TREATMENT Rebuild a v1 `treatment` from what did2.convert.migrators_j.treatment
%   emitted for it when it CONVERTED it (a carried treatment is compared by
%   did2.convert.roundtrip.check directly).
%
%   [V1, SPEC] = did2.convert.roundtrip.treatment(BODIES): BODIES is a cell of
%   the emitted document structs. V1 is the treatment in NDI's v1 shape
%   (treatment.json + base.json at the locked NDI-matlab `main`, 3cb19a8;
%   written by +NDIMaker/treatmentMaker, +database/+metadata/table2treatment,
%   +haley/doImport, +dabrowska/doImport):
%
%     base.id, session_id, datestamp   the manipulation (rebuildBase)
%     depends_on(1) subject_id   the manipulation's `entity_id`, or the
%                               `part_of` parent of the region part it names
%     treatment.ontologyName     statement.variable's node
%     treatment.name             statement.variable's name, compared by
%                                its node ([term names compare by node])
%     treatment.numeric_value    an eye opening ([eye opening is timed]):
%                                the run's carried field (carry-220), NaN
%                                when none (the writers' cell with no
%                                number);
%                                a manipulation of the kind its term states
%                                (termNumberKind): the value's source_value;
%                                a dose / immersion: the `numeric value`
%                                condition (an unlabelled number)
%     treatment.string_value     the manipulation's notes; or the site
%                                observation's or the region part's kind
%                                assertion's term node (the Dab "Target
%                                Location" idiom: the site CURIE); for an
%                                immersion the bath, NCIm:C0179246
%
%   SPEC: the template's other two depends_on entries (manipulation_id,
%   protocol_id) are restated by name when the writer left them empty
%   (ndi.document fills every template entry; an EMPTY one states nothing),
%   so a non-empty `manipulation_id` (table2treatment's group link) is
%   reported lost. `string_value` as a site or bath CURIE compares by node
%   (sameCurie: the registry writes its registered spelling).
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.treatment.

arguments
    bodies cell
end

spec = emptySpec();
v1 = struct();
p = treatmentParts(bodies);
spec.unplaced = p.unplaced;
if isempty(p.manip)
    return;
end
[base, ~] = rebuildBase(p.manip);
[node, name] = termParts(getIn(did2.document.blockOf(p.manip, 'statement'), 'variable'));

[~, eyeKind] = did2.convert.eyeOpeningTerm(node);
carried = did2.convert.migrationReport('carriedFields', char(base.id));
numeric = [];
if ~isempty(eyeKind)
    % [eye opening is timed] (Jess Haley, 2026-12-16): the number is the
    % carried field (carry-220), when the treatment stated one. The migrator
    % carries a finite number only, so no carried field means v1 stated no
    % number: NDI's writers (treatmentMaker, table2treatment) copy a table's
    % numeric cell, and a cell with no number is NaN, which the corpus files
    % hold as the literal NaN (20211116's two natural eye openings, Soph's 39:
    % DID-matlab corpus run 50704017720 and Soph run 50474313599 read them
    % back as [], "v1 null rebuilt []"). It is rebuilt NaN, and a v1 of the
    % same document after a JSON round that wrote the NaN as null (read back
    % empty) is the same no-number (noNumber, below); any number is compared
    % as itself
    numeric = carriedValue(carried, 'treatment.numeric_value', NaN);
elseif any(strcmp(p.kind, {'dose', 'formulation'}))
    numeric = conditionNumber(getIn(did2.document.blockOf(p.manip, 'statement'), 'conditions'));
elseif ~isempty(p.kind)
    numeric = numberOf(cellSource(kindCellOf(p.manip, p.kind)));
end

stringValue = '';
[notes, hasNotes] = getIn(did2.document.blockOf(p.manip, 'statement'), 'notes');
if hasNotes && ~isempty(notes)
    stringValue = char(notes);
elseif ~isempty(p.site)
    stringValue = termParts(kindCellOf(p.site, 'term'));
elseif strcmp(p.kind, 'formulation')
    stringValue = 'NCIm:C0179246';
end

v1.document_class = struct('class_name', 'treatment');
v1.depends_on = struct('name', 'subject_id', 'value', p.subject);
groupId = carriedValue(carried, 'depends_on manipulation_id', '');
if ~isempty(eyeKind) && ~isempty(groupId)
    % an eye opening's group link, held as a carried field (carry-221)
    v1.depends_on(2) = struct('name', 'manipulation_id', 'value', groupId);
end
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'datestamp', base.datestamp);
v1.treatment = struct('ontologyName', node, 'name', name, ...
    'numeric_value', numeric, 'string_value', stringValue);

why = ['a template depends_on entry the writer left empty (ndi.document ' ...
    'writes every entry of treatment.json; an empty one states nothing)'];
for k = 2:3
    spec.equivalents(end+1) = struct('path', sprintf('depends_on(%d).name', k), ...
        'values', {{'manipulation_id', 'protocol_id'}}, 'why', why);
end
spec.same(end+1) = struct('path', 'treatment.string_value', ...
    'fn', @(a, b) sameCurie(a, b), 'why', ['a site or bath CURIE, compared ' ...
    'by node ([spelling is notation]; V_eta_prefix_spelling_plan.md)']);
if ~isempty(eyeKind) && noNumber(numeric)
    % no carried number (above): v1's NaN, or that NaN read back empty from
    % JSON null, is the writer's cell with no number; a finite or infinite
    % v1 number is not
    spec.same(end+1) = struct('path', 'treatment.numeric_value', ...
        'fn', @(a, b) noNumber(a) && noNumber(b), 'why', ['an eye opening ' ...
        'that states no number: NaN, or NaN written as JSON null ([eye opening ' ...
        'is timed]: only a number is carried, carry-220)']);
end
if ~isempty(eyeKind)
    % [eye opening is timed] (Jess Haley, 2026-12-16): "the old ids read as
    % their new ones" (EMPTY:10000008 is EMPTY:0000197; did2.convert.eyeOpeningTerm)
    spec.same(end+1) = struct('path', 'treatment.ontologyName', ...
        'fn', @(a, b) sameEyeTerm(a, b), 'why', ['an eye-opening term''s old id ' ...
        'and its new one are one term ([eye opening is timed])']);
end
% [term names compare by node] (Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md)
spec = nameByNode(spec, 'treatment.name', node);
end

function tf = sameEyeTerm(a, b)
na = did2.convert.eyeOpeningTerm(a);
nb = did2.convert.eyeOpeningTerm(b);
tf = ~isempty(na) && strcmp(na, nb);
end

function tf = noNumber(v)
% no number: empty (JSON null read back), or NaN
tf = isempty(v) || (isnumeric(v) && isscalar(v) && isnan(v));
end

function v = carriedValue(carried, field, default)
% the value the run's migration report holds for FIELD (migrationReport
% 'carriedFields'), else DEFAULT
v = default;
if isempty(carried) || ~isstruct(carried) || ~isfield(carried, 'field')
    return;
end
hit = find(strcmp({carried.field}, field), 1);
if ~isempty(hit)
    v = carried(hit).value;
end
end

function v = conditionNumber(conds)
v = [];
for c = asCell(conds)
    [~, name] = termParts(getIn(c{1}, 'variable'));
    if strcmpi(name, 'numeric value')
        v = numberOf(itemNumbers(c{1}));
        return;
    end
end
end
