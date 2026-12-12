function [result, report] = consumeImageLabels(result, options)
%CONSUMEIMAGELABELS The batch pass that consumes the v1 `ontologyLabel` of an
%   image the migration placed it on.
%
%   [RESULT, REPORT] = did2.convert.consumeImageLabels(RESULT) reads the
%   batch RESULT (did2.convert.v1_to_v2's, after pass 1) and removes every v1
%   `ontologyLabel` whose image migrated with the label as its variable.
%
%   Decided by Jess Haley, 2026-12-11 [an image's label is its variable]
%   (did-schema did_v2_go_forward_class_audit.md, did-schema #535): "The
%   label document is consumed." Decided by Jess Haley, 2026-12-12 [labelled
%   masks migrate; maps wait for the dataset map]: "(2) A closest identifier
%   map (EMPTY:0000132) stays carried whole as v1 and is reported by id as
%   needing the dataset map. Its label stays carried with it under
%   [dependents of a carried document carry]. 'The label document is
%   consumed' applies only where its image migrates." Build pending there:
%   "DID-matlab (`image_stack.m` and the label batch pass, wired at the
%   three call sites `testBatchPassWiring` checks)". migrators_j.image_stack
%   writes the variable (did2.convert.imageLabels, did2.convert.
%   imageLabelTerm); this pass removes the label it came from.
%
%   A label is CONSUMED when all of these hold, and KEPT (carried whole as v1,
%   as pass 1 handed it on) otherwise, counted by reason:
%     - its node is one of the image labels (did2.convert.imageLabelTerm role
%       'image' or 'mask'); a map's label is kept (`kept_map`, its ids in
%       `map_label_ids`), any other label is not touched (`not_an_image_label`)
%     - its `document_id` names a document in the batch (`kept_target_absent`)
%       that migrated to an observation or calculation, not one carried as v1
%       or handed on in its v1 class (`kept_target_carried`)
%     - that document's variable is the label's (`kept_variable_differs`
%       otherwise: the image did not take its label)
%
%   NDI-matlab's second pass applies the same rule in
%   ndi.migrate.internal.ontologyLabelSubjects (the NDI side of this pass),
%   with its copy of the table, ndi.migrate.internal.imageLabelTerm.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: ontologyLabel
%   BATCH-PASS-EMITS: ontologyLabel -> nothing: the label is the variable
%       migrators_j.image_stack already wrote on its image's statement
%   ---------------------------------------------------------------------
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py).
%   BATCH-PASS-READS: ontologyLabel(of an image), observation(image),
%       calculation(image mask)
%   BATCH-PASS-ADDS: NONE -- it builds no document
%   BATCH-PASS-CHANGES: NONE -- it changes no document it keeps
%   BATCH-PASS-REMOVES: ontologyLabel(of an image)
%
%   REPORT (also RESULT.image_label_consumption), denominators first:
%     documents_inspected, documents_unreadable, labels_seen,
%     not_an_image_label, image_labels_seen, consumed, kept_map,
%     kept_target_absent, kept_target_carried, kept_variable_differs,
%     map_label_ids, consumed_ids (each at most 50), migrated_before,
%     migrated_after, ran.
%
%   Options (name-value): Validate (default true), SchemaCache ([]),
%   TargetVersion ('did_v2') -- accepted as every batch pass takes them; this
%   pass builds no document, so nothing is validated.
%
%   See also did2.convert.imageLabels, did2.convert.imageLabelTerm,
%            did2.convert.foldGenericFiles.
arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end
report = struct( ...
    'documents_inspected',   0, ...
    'documents_unreadable',  0, ...
    'labels_seen',           0, ...
    'not_an_image_label',    0, ...
    'image_labels_seen',     0, ...
    'consumed',              0, ...
    'kept_map',              0, ...
    'kept_target_absent',    0, ...
    'kept_target_carried',   0, ...
    'kept_variable_differs', 0, ...
    'map_label_ids',         {{}}, ...
    'consumed_ids',          {{}}, ...
    'migrated_before',       0, ...
    'migrated_after',        0, ...
    'ran',                   false);
result.image_label_consumption = report;
if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.image_label_consumption = report;
    return;
end
docs = reshape(result.migrated, 1, []);
n = numel(docs);
report.ran = true;
report.documents_inspected = n;
report.migrated_before = n;
structs = cell(1, n);
ids = cell(1, n);
for k = 1:n
    try
        s = docs{k};
        if isa(s, 'did2.document'); s = s.toStruct(); end
        structs{k} = s;
        ids{k} = char(did2.document.idOf(s));
    catch
        structs{k} = [];
        ids{k} = '';
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~isempty(ids{k}) && ~isKey(byId, ids{k})
        byId(ids{k}) = k;
    end
end
keep = true(1, n);
for k = 1:n
    s = structs{k};
    if ~isstruct(s) || ~isfield(s, 'document_class') ...
            || ~did2.convert.isOntologyLabelClass(char(s.document_class.class_name))
        continue;
    end
    report.labels_seen = report.labels_seen + 1;
    t = did2.convert.imageLabelTerm(labelNode(s));
    if isempty(t.role)
        report.not_an_image_label = report.not_an_image_label + 1;
        continue;
    end
    report.image_labels_seen = report.image_labels_seen + 1;
    if strcmp(t.role, 'map')
        report.kept_map = report.kept_map + 1;
        report.map_label_ids = capped(report.map_label_ids, ids{k});
        continue;
    end
    target = depValue(s, 'document_id');
    if isempty(target) || ~isKey(byId, target)
        report.kept_target_absent = report.kept_target_absent + 1;
        continue;
    end
    img = structs{byId(target)};
    if did2.schema.isV1Stamp(img, 'Explicit', true) || ~isfield(img, 'document_class') ...
            || ~any(strcmp(char(img.document_class.class_name), {'observation', 'calculation'}))
        % carried: stamped did_v1, or handed on in its v1 class (a
        % subject-less imageStack is passed through unstamped)
        report.kept_target_carried = report.kept_target_carried + 1;
        continue;
    end
    if ~strcmp(variableNode(img), char(t.variable.node))
        report.kept_variable_differs = report.kept_variable_differs + 1;
        continue;
    end
    keep(k) = false;
    report.consumed = report.consumed + 1;
    report.consumed_ids = capped(report.consumed_ids, ids{k});
end
result.migrated = docs(keep);
report.migrated_after = numel(result.migrated);
result.image_label_consumption = report;
end

function c = capped(c, id)
if numel(c) < 50
    c{end+1} = id;
end
end

function v = variableNode(s)
% the statement's variable node, in either layout ('' when none)
v = '';
try
    st = did2.document.blockOf(s, 'statement');
    if isstruct(st) && isfield(st, 'variable') && isstruct(st.variable) ...
            && isfield(st.variable, 'node')
        v = char(st.variable.node);
    end
catch
end
end

function n = labelNode(b)
n = '';
for blk = {'ontologyLabel', 'ontology_label'}
    if ~isfield(b, blk{1}) || ~isstruct(b.(blk{1})); continue; end
    s = b.(blk{1});
    for f = {'ontologyNode', 'ontology_node'}
        if isfield(s, f{1}) && (ischar(s.(f{1})) || isstring(s.(f{1})))
            n = strtrim(char(string(s.(f{1}))));
            return;
        end
    end
end
end

function v = depValue(b, name)
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    for f = {'value', 'document_id'}
        if isfield(e, f{1}) && (ischar(e.(f{1})) || isstring(e.(f{1}))) ...
                && strlength(string(e.(f{1}))) > 0
            v = char(string(e.(f{1})));
            return;
        end
    end
end
end
