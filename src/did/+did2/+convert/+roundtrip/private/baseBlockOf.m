function blk = baseBlockOf(doc)
%BASEBLOCKOF The root class's fields of the document DOC (`base` today), in
%   either layout; [] when DOC has neither shape.
%
%   NESTED: DOC.base, exactly as getIn(DOC, 'base') and DOC.base read it.
%   FLAT (did-schema #414, [flat document layout is the target], Jess Haley,
%   2026-11-30): the root declares `id` and the creation timestamp, kept at
%   the top level, so the view holds those of DOC's top-level fields:
%   `id`, `creation_timestamp`, `document_creation_timestamp` (both names:
%   [document_creation_timestamp], 2026-12-01, siblings first). Any other
%   top-level field (an entity's or a method's `name`) is not a base field,
%   so a read of base.name finds nothing on a flat document, as it finds
%   nothing on a nested v2 one (V2 `base` declares no `name`).
blk = [];
if ~isstruct(doc) || ~isscalar(doc)
    return;
end
if isfield(doc, 'base')
    if isstruct(doc.base) && isscalar(doc.base)
        blk = doc.base;
    end
    return;
end
if ~isfield(doc, 'id')
    return;
end
blk = struct();
for f = {'id', 'creation_timestamp', 'document_creation_timestamp'}
    if isfield(doc, f{1})
        blk.(f{1}) = doc.(f{1});
    end
end
end
