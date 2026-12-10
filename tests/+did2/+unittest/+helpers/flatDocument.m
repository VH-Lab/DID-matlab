function f = flatDocument(doc, flat)
%FLATDOCUMENT The flat document that states what the nested v2 document DOC
%   states, on the flat schema FLAT.
%
%   F = did2.unittest.helpers.flatDocument(DOC, FLAT). DOC is a v2 document
%   (a struct or did2.document) in today's nested layout, as did2.convert
%   emits it on did-schema `main`; FLAT is the did2.schema.cache of a flat
%   copy of the loaded schema (did2.unittest.helpers.flatLayoutSchema, with
%   'KindCells', true). F is DOC in the flat layout (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]; 2026-12-02 [a quantity
%   cell is named for its kind]; 2026-12-03 [external is declared on value,
%   not in the kind cell]), as did2.build writes one on that schema:
%     - the envelope (document_class, depends_on, files, file) is kept;
%     - every block's fields go to the top level (`base`'s id and creation
%       timestamp included), in the order the blocks come;
%     - a value kind's cell, its block's `value`, takes the kind's name
%       where FLAT's class declares a field named for itself (`term`, `mass`);
%     - `value`'s data-body flag `data_body` is `external` where FLAT's
%       `value` declares `external`.
%   A name two blocks hold with different values is an error
%   (flatDocument:ambiguousField), as did2.build refuses it. A document
%   stamped did_v1 is returned as given: a carried v1 document stays nested
%   ([no nested v2; layout switch is temporary], Jess Haley, 2026-12-01). A
%   document already flat (top-level `id`, no `base`: one migrated on a flat
%   schema) is returned as given.
%
%   It moves fields and renames two kinds of field; it does not read or
%   change a value. The tests that use it validate F on FLAT, which is what
%   shows it is the flat shape.
%
%   See also did2.unittest.helpers.flatLayoutSchema, did2.build.document.
if isa(doc, 'did2.document')
    doc = doc.toStruct();
end
if ~isstruct(doc) || ~isscalar(doc) || did2.schema.isV1Stamp(doc, 'Explicit', true) ...
        || (~isfield(doc, 'base') && isfield(doc, 'id'))
    f = doc;   % carried v1, or already flat (a migration on a flat schema)
    return;
end
envelope = {'document_class', 'depends_on', 'files', 'file'};
f = struct();
f.document_class = doc.document_class;
if isfield(doc, 'depends_on')
    f.depends_on = doc.depends_on;
end
from = struct();
blocks = fieldnames(doc);
for b = 1:numel(blocks)
    block = blocks{b};
    if any(strcmp(block, envelope))
        continue;
    end
    blk = doc.(block);
    if ~isstruct(blk) || ~isscalar(blk)
        error('flatDocument:notABlock', ...
            'top-level field "%s" of a nested document is not a class block', block);
    end
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        name = fns{j};
        target = name;
        if strcmp(name, 'value') && ~strcmp(block, 'value') && declares(flat, block, block)
            target = block;     % the kind cell, named for its kind
        elseif strcmp(block, 'value') && strcmp(name, 'data_body') ...
                && declares(flat, 'value', 'external')
            target = 'external';
        end
        if isfield(f, target)
            if ~isequaln(f.(target), blk.(name))
                error('flatDocument:ambiguousField', ...
                    'field "%s" is held by blocks %s and %s with different values', ...
                    target, from.(target), block);
            end
            continue;
        end
        f.(target) = blk.(name);
        from.(target) = block;
    end
end
for e = {'files', 'file'}
    if isfield(doc, e{1})
        f.(e{1}) = doc.(e{1});
    end
end
end

function tf = declares(cache, className, fieldName)
% does CLASSNAME declare a field FIELDNAME itself on CACHE's schema
tf = false;
if ~cache.hasClass(className)
    return;
end
own = cache.ownFields(className);
for k = 1:numel(own)
    if isstruct(own{k}) && isfield(own{k}, 'name') && strcmp(char(own{k}.name), fieldName)
        tf = true;
        return;
    end
end
end
