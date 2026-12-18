function [docs, report] = carryUnchangedAsV1(docs, passthrough, sourceBodies)
%CARRYUNCHANGEDASV1 Store each document no step changed as its v1 source, stamped 'did_v1'.
%
%   [DOCS, REPORT] = did2.convert.carryUnchangedAsV1(DOCS, PASSTHROUGH, SOURCEBODIES)
%   is the last step before a DID-side caller stores a migrated batch. DOCS is
%   the cell of did2.document the caller's pipeline produced (pass 1, and any
%   batch passes it ran). PASSTHROUGH is pass 1's record of the v1 documents no
%   migrator changed (did2.convert.v1_to_v2's result.passthrough: input_index,
%   id, class_name, body -- the body pass 1 emitted). SOURCEBODIES is the v1
%   input, in pass 1's order (structs, JSON text or did2.document).
%
%   Decided by Jess Haley, 2026-10-24 [passthrough stays v1] and [passthrough
%   stays v1: how] (did-schema did_v2_go_forward_class_audit.md): a v1 document
%   the migration carries through unchanged is stored as a v1 document, stamped
%   'did_v1' ([document stamps], 2026-10-25); "unchanged" is judged after the
%   whole pipeline. Since Decided by Jess Haley, 2026-12-16 [unchanged
%   passthroughs are v1 as written], pass 1 already emits such a document
%   exactly as v1 wrote it, stamped did_v1 (before, it was stamped did_v2 with
%   its base fields renamed), so for one still unchanged here the replacement
%   below is the body it already is; what this step still decides is which
%   recorded documents a later step changed. NDI-matlab's
%   ndi.migrate.internal.carryUnchangedAsV1 does this at the end of
%   ndi.migrate.local; this is the same step for a pipeline that ends on the
%   DID side (did2.convert.fromV1Database, and tests that store the fixture
%   corpus), so what it stores is what ndi.migrate.local would store for those
%   documents, and no stored did_v2 document keeps the nested v1 `base`
%   (Waltham-Data-Science/did-schema#580: the `ontologyLabel` documents pass 1
%   hands on, carry-096, were stored by the fixture test as did_v2 with
%   `base.creation_timestamp`).
%
%   A recorded document is unchanged when the document of its id in DOCS is
%   still IDENTICAL (isequaln) to the body pass 1 emitted for it. It is then
%   replaced by its v1 SOURCE body with document_class.schema_version =
%   'did_v1' and nothing else changed. did2.database.sqlitedb stores such a
%   document without V_eta validation.
%
%   REPORT (denominators first, unconditionally):
%     documents_inspected     numel(DOCS)
%     passed_through_pass_one numel(PASSTHROUGH)
%     carried_as_v1           of those, replaced by their v1 source ('did_v1')
%     changed_after_pass_one  present, but a later step changed it
%     absent_at_end           no document of that id in DOCS
%     not_a_source            the input position is past SOURCEBODIES
%     source_unreadable       the source body could not be read as a document
%     source_id_mismatch      the source at that position has another id
%   The six outcomes after the first two sum to passed_through_pass_one.
%
%   See also did2.convert.v1_to_v2, did2.convert.fromV1Database,
%            did2.convert.roundtrip.wholeBatch, did2.database.sqlitedb.
arguments
    docs cell
    passthrough struct
    sourceBodies
end
if ~iscell(sourceBodies)
    sourceBodies = num2cell(sourceBodies);
end
report = struct( ...
    'documents_inspected',     numel(docs), ...
    'passed_through_pass_one', numel(passthrough), ...
    'carried_as_v1',           0, ...
    'changed_after_pass_one',  0, ...
    'absent_at_end',           0, ...
    'not_a_source',            0, ...
    'source_unreadable',       0, ...
    'source_id_mismatch',      0);
if isempty(passthrough)
    return;
end
% id -> position in DOCS (the first, if an id repeats)
where = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docs)
    id = idOf(docs{k});
    if ~isempty(id) && ~isKey(where, id)
        where(id) = k;
    end
end
for r = 1:numel(passthrough)
    rec = passthrough(r);
    if rec.input_index < 1 || rec.input_index > numel(sourceBodies)
        report.not_a_source = report.not_a_source + 1;
        continue;
    end
    id = char(rec.id);
    if isempty(id) || ~isKey(where, id)
        report.absent_at_end = report.absent_at_end + 1;
        continue;
    end
    j = where(id);
    if ~isequaln(docs{j}.toStruct(), rec.body)
        report.changed_after_pass_one = report.changed_after_pass_one + 1;
        continue;
    end
    src = readSource(sourceBodies{rec.input_index});
    if isempty(src)
        report.source_unreadable = report.source_unreadable + 1;
        continue;
    end
    if ~strcmp(idOf(src), id)
        report.source_id_mismatch = report.source_id_mismatch + 1;
        continue;
    end
    src.document_class.schema_version = 'did_v1';
    docs{j} = did2.document(src);
    report.carried_as_v1 = report.carried_as_v1 + 1;
end
end

function id = idOf(d)
id = '';
if isa(d, 'did2.document')
    d = d.toStruct();
end
if isstruct(d) && isscalar(d)
    v = did2.document.idOf(d);
    if isstring(v) && isscalar(v), v = char(v); end
    if ischar(v), id = v; end
end
end

function s = readSource(raw)
% The v1 source as a struct with a document_class block, or [] when it is not one.
s = [];
try
    if isstruct(raw) && isscalar(raw)
        s = raw;
    elseif ischar(raw) || (isstring(raw) && isscalar(raw))
        s = jsondecode(char(raw));
    elseif isa(raw, 'did2.document')
        s = raw.toStruct();
    end
catch
    s = [];
end
if ~isstruct(s) || ~isscalar(s) || ~isfield(s, 'document_class') ...
        || ~isstruct(s.document_class) || ~isscalar(s.document_class)
    s = [];
end
end
