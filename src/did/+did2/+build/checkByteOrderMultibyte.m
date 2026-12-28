function report = checkByteOrderMultibyte(owner, bodies, options)
%CHECKBYTEORDERMULTIBYTE A sampled body states its byte order when its data is multi-byte.
%
%   REPORT = did2.build.checkByteOrderMultibyte(OWNER, BODIES) checks the
%   `sampled_body` documents of BODIES (a cell of documents) whose `owner_id`
%   names OWNER, against OWNER's `data_type`, and raises
%   did2:build:ruleViolated (naming rule `byte_order_multibyte`) when
%     * the type is MULTI-BYTE (did2.build.isMultibyteDataType) and a body
%       leaves `byte_order` empty while the run's migration report does not
%       list `byte_order` as a gap of that body; or
%     * the type is ONE byte (did2.build.isSingleByteDataType) and a body
%       gives a `byte_order`, once the loaded schema declares the rule on
%       sampled_body (before that it is counted, not refused).
%   OWNER is the document whose value the bodies hold (a statement, or a
%   standalone value document); each document is a built document struct
%   (did2.build.*) or a did2.document. An OWNER that names no `data_type`, or
%   one that is neither, is not this rule's question (`data_type_when_bytes`
%   is): its bodies are counted and not checked.
%
%   Options:
%     'SchemaCache'  the schema asked whether it declares the rule (default:
%                    the migration's, did2.schema.migrationCache, else the
%                    shared cache; a schema that cannot be read declares
%                    nothing)
%
%   REPORT, denominator first:
%     bodies_inspected   the owned sampled bodies read
%     data_type          OWNER's `data_type` ('' when it names none)
%     stated             bodies that give a byte_order
%     gap_listed         multi-byte bodies with none, listed as a gap
%     single_byte_none   one-byte bodies with none (as the field asks)
%     not_checked        bodies of an owner with no or an unknown data_type
%     rule_declared      the loaded schema declares the rule on sampled_body
%     outcomes           struct array {id, outcome}, one per body inspected:
%                        'stated', 'gap_listed', 'single_byte_none',
%                        'single_byte_stated' (counted only while the rule is
%                        not declared), 'not_checked'
%
%   THE DECISIONS (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%     Decided by Jess Haley, 2026-12-27 [one consistency batch] (the
%       2026-12-27 v2 schema review's D10; VH-Lab/DID-matlab#750,
%       Waltham-Data-Science/did-schema#670): did-schema sampled_body.json
%       says `byte_order` is "REQUIRED in practice whenever `data_type` is
%       multi-byte; meaningless, and left empty, for single-byte data" in
%       prose only; the fix is the rule `byte_order_multibyte`.
%     Decided by Jess Haley, 2026-12-28 [an unstated byte order is a gap]:
%       multi-byte data whose source never states its byte order leaves
%       `byte_order` out and lists it as a gap in the migration report; the
%       rule accepts a listed gap (no assumed 'little'). The gap is listed on
%       the BODY, the document whose field it is (did2.build.sampledBody
%       'Gaps'), as every gap names a field of its own document
%       (did2.schema.reportedGaps).
%     The one-byte half refused only once the schema declares the rule is
%       the builder's choice of 2026-12-28 (recorded with VH-Lab/DID-matlab#750).
%
%   The element type is on the OWNER, never on the body ("a sampled_body
%   never repeats it", value.json `data_type`), so a check of one body cannot
%   see it: checkRules knows the rule by name and a caller holding the owner
%   and its bodies calls this (as did2.build.checkTimeOrigins and
%   did2.build.checkReceptiveFieldPlanes). The migrators that write sampled
%   bodies of v1 binaries call it through +migrators_j/private/jByteOrderCheck,
%   which counts each outcome in the run's notes (kind 'byte_order';
%   did2.convert.byteOrderCounts).
%
%   See also did2.build.sampledBody, did2.build.isMultibyteDataType,
%   did2.convert.byteOrderCounts.

arguments
    owner
    bodies = {}
    options.SchemaCache = []
end

owner = asStruct(owner);
oid = char(did2.document.idOf(owner));
dataType = ownerDataType(owner);
multi = did2.build.isMultibyteDataType(dataType);
oneByte = did2.build.isSingleByteDataType(dataType);
declared = ruleDeclared(options.SchemaCache);
report = struct('bodies_inspected', 0, 'data_type', dataType, 'stated', 0, ...
    'gap_listed', 0, 'single_byte_none', 0, 'not_checked', 0, ...
    'rule_declared', declared, 'outcomes', struct('id', {}, 'outcome', {}));
if ~iscell(bodies)
    if isstruct(bodies); bodies = num2cell(bodies(:)'); else; bodies = {bodies}; end
end
for k = 1:numel(bodies)
    b = asStruct(bodies{k});
    if ~isSampledBody(b) || ~any(strcmp(edgeIds(b, 'owner_id'), oid))
        continue;
    end
    bid = char(did2.document.idOf(b));
    report.bodies_inspected = report.bodies_inspected + 1;
    order = byteOrderOf(b);
    if ~multi && ~oneByte
        outcome = 'not_checked';
        report.not_checked = report.not_checked + 1;
    elseif multi && ~isempty(order)
        outcome = 'stated';
        report.stated = report.stated + 1;
    elseif multi
        if ~listsGap(b)
            error('did2:build:ruleViolated', ...
                ['byte_order_multibyte (sampled_body %s of %s): the owner''s ' ...
                 '`data_type` is %s, a multi-byte type, so `byte_order` ' ...
                 '(''little'' or ''big'') must be given, or listed as a gap of ' ...
                 'the body in the run''s migration report when the source never ' ...
                 'states it ([an unstated byte order is a gap]).'], bid, oid, dataType);
        end
        outcome = 'gap_listed';
        report.gap_listed = report.gap_listed + 1;
    elseif isempty(order)
        outcome = 'single_byte_none';
        report.single_byte_none = report.single_byte_none + 1;
    else
        if declared
            error('did2:build:ruleViolated', ...
                ['byte_order_multibyte (sampled_body %s of %s): the owner''s ' ...
                 '`data_type` is %s, one byte per datum, so `byte_order` is ' ...
                 'meaningless and left empty (got ''%s'').'], bid, oid, dataType, order);
        end
        outcome = 'single_byte_stated';
        report.stated = report.stated + 1;
    end
    report.outcomes(end+1) = struct('id', bid, 'outcome', outcome);
end
end

function order = byteOrderOf(b)
order = '';
blk = did2.document.blockOf(b, 'sampled_body');
if isempty(blk); blk = b; end
if isstruct(blk) && isfield(blk, 'byte_order') ...
        && (ischar(blk.byte_order) || isstring(blk.byte_order))
    order = strtrim(char(blk.byte_order));
end
end

function tf = listsGap(b)
% the run's migration report lists `byte_order` as a gap of body B, under
% either layout's path ('byte_order', 'sampled_body.byte_order')
fields = did2.schema.reportedGaps(b);
tf = any(strcmp(fields, 'byte_order') | strcmp(fields, 'sampled_body.byte_order'));
end

function tf = ruleDeclared(cache)
tf = false;
try
    if isempty(cache); cache = did2.schema.migrationCache(); end
    if isempty(cache); cache = did2.schema.cache.shared(); end
    chain = [{'sampled_body'}, reshape(cellstr(cache.classChain('sampled_body')), 1, [])];
    for c = 1:numel(chain)
        s = cache.getClass(chain{c});
        if ~isfield(s, 'rules') || isempty(s.rules); continue; end
        rules = s.rules;
        if isstruct(rules); rules = num2cell(rules); end
        if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') ...
                && strcmp(char(r.name), 'byte_order_multibyte'), rules))
            tf = true;
            return;
        end
    end
catch
    tf = false;
end
end

function t = ownerDataType(owner)
% the owner's `data_type`: on the `value` block (nested layout) or the flat
% document itself
t = '';
blk = did2.document.blockOf(owner, 'value');
for s = {blk, owner}
    v = s{1};
    if isstruct(v) && isscalar(v) && isfield(v, 'data_type') ...
            && (ischar(v.data_type) || isstring(v.data_type)) && ~isempty(v.data_type)
        t = strtrim(char(v.data_type));
        return;
    end
end
end

function tf = isSampledBody(b)
tf = false;
if ~isstruct(b) || ~isscalar(b) || ~isfield(b, 'document_class') ...
        || ~isstruct(b.document_class)
    return;
end
dc = b.document_class;
tf = isfield(dc, 'class_name') && strcmp(char(dc.class_name), 'sampled_body');
if tf || ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
    return;
end
sc = dc.superclasses;
if iscell(sc); items = sc(:)'; else; items = num2cell(sc(:)'); end
for k = 1:numel(items)
    if isstruct(items{k}) && isfield(items{k}, 'class_name') ...
            && strcmp(char(items{k}.class_name), 'sampled_body')
        tf = true;
        return;
    end
end
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

function ids = edgeIds(doc, name)
ids = {};
if ~isstruct(doc) || ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
deps = doc.depends_on;
if ~iscell(deps)
    deps = num2cell(deps);
end
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        ids{end+1} = char(d.document_id); %#ok<AGROW>
    elseif isfield(d, 'value') && ~isempty(d.value)
        ids{end+1} = char(d.value); %#ok<AGROW>
    end
end
end
