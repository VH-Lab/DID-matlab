function subjects = probemapSubjects(action, arg)
%PROBEMAPSUBJECTS The subjectstrings the batch's epochprobemap rows name for
%   each probe, so a probe recorded from several subjects can be found before
%   it is migrated.
%
%   WHY. A v1 element names ONE subject. did2.convert.resolveEpochProbemap
%   mints one observation per probe-map row, its specimen the row's
%   subjectstring, and retires the element's `observes` relation once an
%   observation carries the pair. A probe whose rows name two or more
%   subjects (4 Dab probes) then has observations of two specimens, and its
%   v1 subject link and `direct` flag cannot be rebuilt (the whole-batch
%   round trip: "the observations this element is the instrument of name 2
%   specimens (a v1 element has one subject)"). Which subject such a probe
%   "has" is the dataset's question: [dataset-specific logic leaves the
%   generic migration] (Jess Haley, 2026-10-26) and the lossless rule, so the
%   generic stage carries the element whole as v1 (migrators_j.element) and
%   the dataset map decides (did-schema docs/V2_PLAN.md G94).
%
%   A per-document migrator cannot follow an edge, so did2.convert.v1_to_v2
%   indexes the batch before the first migrator runs (as
%   did2.convert.nTrodeElectrodeCounts).
%
%   did2.convert.probemapSubjects('reset')        forget all
%   did2.convert.probemapSubjects('load', BODIES) index the cell BODIES
%       (structs or JSON text): every v1 `element` (its session, name and
%       reference) and every epochprobemap row held by an
%       `epochfiles_ingested` (its session, name, reference and non-empty
%       subjectstring). Adds to what is held; v1_to_v2 resets first.
%   SUBJECTS = did2.convert.probemapSubjects('get', ELEMENTID): the distinct
%       non-empty subjectstrings of the rows that name the v1 element
%       ELEMENTID ({} when none). A row names its probe as
%       resolveEpochProbemap joins it: session, name and reference (the
%       reference compared as text, an integer as int2str writes it).
%   OTHERS = did2.convert.probemapSubjects('others', ELEMENTID): those of
%       SUBJECTS that are not the element's own subject, the
%       `subject.local_identifier` of the v1 `subject` its `depends_on
%       subject_id` names (the column holds a local identifier, as
%       resolveEpochProbemap joins it). {} when the element names no subject
%       or its subject is not in the batch (nothing to compare with).
%       Decided by Jess Haley, 2026-11-26 (on VH-Lab/NDI-matlab#1309: "This
%       is malformed v1", then "Yes"): such an element is malformed v1 and is
%       carried whole, citing carry-170 (migrators_j.element). In the corpora
%       (2026-11-26): Dab 6 elements, the 4 two-subject probes carry-170
%       already carried and 2 stimulators; B, 20211116, JH, Soph and PRED 0.
%   TYPES = did2.convert.probemapSubjects('othertypes', ELEMENTID): the
%       distinct `type` texts (trimmed, compared exactly, as
%       resolveEpochProbemap compares a stimulator row's type with its
%       element's) of the rows that name the v1 element ELEMENTID and are not
%       its own `element.type`. {} when no row names it or every row states
%       its type. Decided by Jess Haley, 2026-11-30 [probe map type mismatch
%       is malformed] (did-schema did_v2_go_forward_class_audit.md;
%       VH-Lab/DID-matlab#486): such a row is malformed, as a row naming
%       another subject is under carry-170, and the element is carried whole
%       as v1 citing carry-170 (migrators_j.element).
%   did2.convert.probemapSubjects('markCarried', ELEMENTID): record that
%       migrators_j.element carried the v1 element ELEMENTID whole as
%       malformed under carry-170 (one of the three rules above).
%   IDS = did2.convert.probemapSubjects('carried'): the ids so recorded, in
%       the order recorded ({} when none). did2.convert.v1_to_v2 keeps them
%       as RESULT.elements_carried_malformed, for
%       did2.convert.resolveEpochProbemap: Decided by Jess Haley, 2026-12-11
%       [an epoch file kept for a malformed element is malformed] (did-schema
%       did_v2_go_forward_class_audit.md), an epochfiles_ingested kept only
%       because the element its rows name was carried so is noted malformed
%       by dependency, citing that element and carry-170.
%   P = did2.convert.probemapSubjects('probe', ELEMENTID): the v1 element
%       ELEMENTID as a probe-map row names it, a struct with fields
%       session_id, name, reference (text, as 'get' compares it) and type
%       (trimmed); [] when the element is not indexed. Read by
%       did2.convert.resolveDeferredBaths for a bath's clock from the
%       ingested epoch table (Decided by Jess Haley, 2026-12-18 [bath clock
%       from the ingested epoch table], did-schema
%       did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#701).
%   C = did2.convert.probemapSubjects('census'): what the index holds, for a
%       corpus run to print, denominator first: C.elements (v1 elements
%       indexed), C.elements_named (of those, named by at least one probe-map
%       row), C.elements_other_subject ('others' not empty) and
%       C.elements_other_type ('othertypes' not empty).
%
%   See also did2.convert.migrators_j.element, did2.convert.nTrodeElectrodeCounts,
%            did2.convert.resolveEpochProbemap.

arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'get', 'others', ...
        'othertypes', 'census', 'markCarried', 'carried', 'probe'})}
    arg = []
end

persistent elements rowSubjects elementSubject subjectNames rowTypes elementType carriedMalformed
persistent elementProbe
if isempty(elementProbe) || ~isa(elementProbe, 'containers.Map')
    elementProbe = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(carriedMalformed) || ~iscell(carriedMalformed)
    carriedMalformed = {};
end
if isempty(rowTypes) || ~isa(rowTypes, 'containers.Map')
    rowTypes = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(elementType) || ~isa(elementType, 'containers.Map')
    elementType = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isempty(elements) || ~isa(elements, 'containers.Map')
    elements = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isempty(elementSubject) || ~isa(elementSubject, 'containers.Map')
    elementSubject = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isempty(subjectNames) || ~isa(subjectNames, 'containers.Map')
    subjectNames = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isempty(rowSubjects) || ~isa(rowSubjects, 'containers.Map')
    rowSubjects = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
subjects = {};
switch action
    case 'reset'
        elements = containers.Map('KeyType', 'char', 'ValueType', 'char');
        rowSubjects = containers.Map('KeyType', 'char', 'ValueType', 'any');
        elementSubject = containers.Map('KeyType', 'char', 'ValueType', 'char');
        subjectNames = containers.Map('KeyType', 'char', 'ValueType', 'char');
        rowTypes = containers.Map('KeyType', 'char', 'ValueType', 'any');
        elementType = containers.Map('KeyType', 'char', 'ValueType', 'char');
        elementProbe = containers.Map('KeyType', 'char', 'ValueType', 'any');
        carriedMalformed = {};
    case 'markCarried'
        id = char(arg);
        if ~isempty(id) && ~any(strcmp(carriedMalformed, id))
            carriedMalformed{end+1} = id;
        end
    case 'carried'
        subjects = carriedMalformed;
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                if ~contains(b, '"element"') && ~contains(b, 'epochprobemap') ...
                        && ~contains(b, '"subject"')
                    continue;
                end
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
            switch classOf(b)
                case 'element'
                    el = blockOf(b, 'element');
                    id = baseText(b, 'id');
                    if isempty(id); continue; end
                    elements(id) = rowKey(baseText(b, 'session_id'), ...
                        textOf(fieldOf(el, 'name')), refText(fieldOf(el, 'reference')));
                    sj = subjectIdOf(b);
                    if ~isempty(sj)
                        elementSubject(id) = sj;
                    end
                    elementType(id) = strtrim(textOf(fieldOf(el, 'type')));
                    elementProbe(id) = struct( ...
                        'session_id', strtrim(baseText(b, 'session_id')), ...
                        'name', strtrim(textOf(fieldOf(el, 'name'))), ...
                        'reference', refText(fieldOf(el, 'reference')), ...
                        'type', elementType(id));
                case 'subject'
                    id = baseText(b, 'id');
                    if isempty(id); continue; end
                    subjectNames(id) = strtrim(textOf(fieldOf(blockOf(b, 'subject'), 'local_identifier')));
                case 'epochfiles_ingested'
                    pm = textOf(fieldOf(blockOf(b, 'epochfiles_ingested'), 'epochprobemap'));
                    if isempty(pm); continue; end
                    session = baseText(b, 'session_id');
                    rows = parseRows(pm);
                    for r = 1:numel(rows)
                        key = rowKey(session, rows(r).name, rows(r).reference);
                        % every row's type, whatever its subjectstring
                        if isKey(rowTypes, key)
                            have = rowTypes(key);
                            if ~any(strcmp(have, rows(r).type))
                                rowTypes(key) = [have, {rows(r).type}];
                            end
                        else
                            rowTypes(key) = {rows(r).type};
                        end
                        if isempty(rows(r).subjectstring); continue; end
                        if isKey(rowSubjects, key)
                            have = rowSubjects(key);
                            if ~any(strcmp(have, rows(r).subjectstring))
                                rowSubjects(key) = [have, {rows(r).subjectstring}];
                            end
                        else
                            rowSubjects(key) = {rows(r).subjectstring};
                        end
                    end
            end
        end
    case 'get'
        id = char(arg);
        if isempty(id) || ~isKey(elements, id); return; end
        key = elements(id);
        if isKey(rowSubjects, key)
            subjects = rowSubjects(key);
        end
    case 'others'
        id = char(arg);
        if isempty(id) || ~isKey(elements, id) || ~isKey(elementSubject, id)
            return;
        end
        sj = elementSubject(id);
        if ~isKey(subjectNames, sj) || isempty(subjectNames(sj))
            return;   % its subject is not in the batch: nothing to compare
        end
        key = elements(id);
        if isKey(rowSubjects, key)
            named = rowSubjects(key);
            subjects = named(~strcmp(named, subjectNames(sj)) & ~strcmp(named, sj));
        end
    case 'probe'
        id = char(arg);
        subjects = [];
        if ~isempty(id) && isKey(elementProbe, id)
            subjects = elementProbe(id);
        end
    case 'othertypes'
        subjects = otherTypes(char(arg), elements, elementType, rowTypes);
    case 'census'
        ids = keys(elements);
        c = struct('elements', numel(ids), 'elements_named', 0, ...
            'elements_other_subject', 0, 'elements_other_type', 0);
        for k = 1:numel(ids)
            key = elements(ids{k});
            if isKey(rowTypes, key)
                c.elements_named = c.elements_named + 1;
            end
            if ~isempty(did2.convert.probemapSubjects('others', ids{k}))
                c.elements_other_subject = c.elements_other_subject + 1;
            end
            if ~isempty(otherTypes(ids{k}, elements, elementType, rowTypes))
                c.elements_other_type = c.elements_other_type + 1;
            end
        end
        subjects = c;
end
end

function types = otherTypes(id, elements, elementType, rowTypes)
% the types of the rows naming element ID that are not its own `element.type`
types = {};
if isempty(id) || ~isKey(elements, id) || ~isKey(elementType, id)
    return;
end
key = elements(id);
if isKey(rowTypes, key)
    named = rowTypes(key);
    types = named(~strcmp(named, elementType(id)));
end
end

function v = subjectIdOf(b)
% the element's `depends_on subject_id` value, '' when none
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on'); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
if ~iscell(d); return; end
for k = 1:numel(d)
    e = d{k};
    if isstruct(e) && isfield(e, 'name') && strcmp(char(e.name), 'subject_id') ...
            && isfield(e, 'value') && (ischar(e.value) || (isstring(e.value) && isscalar(e.value)))
        v = strtrim(char(e.value));
        return;
    end
end
end

function rows = parseRows(s)
% name / reference / subjectstring of each row of a serialized epochprobemap
% (NDI epochprobemap_daqsystem.serialize), read as resolveEpochProbemap reads
% it: with an unrecognised header every non-empty line is a row
rows = struct('name', {}, 'reference', {}, 'type', {}, 'subjectstring', {});
tab = sprintf('\t');
lines = strsplit(char(s), sprintf('\n'), 'CollapseDelimiters', false);
lines = lines(~cellfun(@(l) isempty(strtrim(l)), lines));
if isempty(lines); return; end
expected = {'name', 'reference', 'type', 'devicestring', 'subjectstring'};
h = strsplit(lines{1}, tab, 'CollapseDelimiters', false);
if numel(h) == numel(expected) && all(cellfun(@(a, b) strcmpi(strtrim(a), b), h, expected))
    lines = lines(2:end);
end
for i = 1:numel(lines)
    c = strsplit(lines{i}, tab, 'CollapseDelimiters', false);
    c(end+1:5) = {''};
    rows(end+1) = struct('name', strtrim(c{1}), 'reference', strtrim(c{2}), ...
        'type', strtrim(c{3}), 'subjectstring', strtrim(c{5})); %#ok<AGROW>
end
end

function k = rowKey(session, name, reference)
k = sprintf('%s\t%s\t%s', strtrim(char(session)), strtrim(char(name)), strtrim(char(reference)));
end

function s = refText(r)
% a reference as text: an integer as int2str writes it, other numbers to 17
% digits, text trimmed
s = '';
if ischar(r) || (isstring(r) && isscalar(r))
    s = strtrim(char(r));
elseif (isnumeric(r) || islogical(r)) && isscalar(r)
    if r == round(r)
        s = int2str(r);
    else
        s = num2str(r, 17);
    end
end
end

function c = classOf(b)
c = '';
if isstruct(b) && isscalar(b) && isfield(b, 'document_class') ...
        && isstruct(b.document_class) && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function blk = blockOf(b, name)
blk = struct();
if isfield(b, name) && isstruct(b.(name)) && isscalar(b.(name))
    blk = b.(name);
end
end

function v = fieldOf(s, name)
v = [];
if isstruct(s) && isfield(s, name); v = s.(name); end
end

function t = textOf(v)
t = '';
if ischar(v) || (isstring(v) && isscalar(v)); t = char(v); end
end

function t = baseText(b, name)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(b))
    t = did2.document.idOf(b);   % either layout: `id` flat, `base.id` nested
    return;
end
t = textOf(fieldOf(blockOf(b, 'base'), name));
end
