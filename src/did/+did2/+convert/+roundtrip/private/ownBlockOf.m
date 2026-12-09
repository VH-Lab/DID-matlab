function blk = ownBlockOf(doc, className)
%OWNBLOCKOF The fields class CLASSNAME declares itself in the document DOC,
%   in either layout, as one struct; [] when DOC has no such block.
%
%   NESTED: the block DOC.(CLASSNAME) (did2.document.blockOf), exactly as
%   getIn(DOC, CLASSNAME) read it before.
%
%   FLAT (did-schema #414, [flat document layout is the target], Jess Haley,
%   2026-11-30: every field at the top level, no class blocks): the top-level
%   fields of DOC that CLASSNAME declares itself (did2.schema.cache/ownFields
%   of the shared schema), when CLASSNAME is in DOC's class chain. A flat
%   document has no block to hand to others(), the unplaced-field check: the
%   whole document would list every other class's fields as unplaced. A
%   top-level field no class declares is the validator's to refuse
%   (validateDocument), not this reader's.
blk = did2.document.blockOf(doc, className);
if isempty(blk) || isfield(doc, 'base') || ~isfield(doc, 'id')
    return;   % nested, or not in the chain
end
cache = did2.schema.cache.shared();
if ~cache.hasClass(className) && did2.convert.isAcquisitionConfiguration(className)
    % the configuration under its other name ([acquisition configuration
    % renamed]): its own fields are those of the class the schema holds
    className = did2.convert.acquisitionConfigurationClass();
end
if ~cache.hasClass(className)
    return;   % a class the schema does not hold: the document as given
end
own = cache.ownFields(className);
view = struct();
for k = 1:numel(own)
    if ~isstruct(own{k}) || ~isfield(own{k}, 'name')
        continue;
    end
    f = char(own{k}.name);
    if isfield(doc, f)
        view.(f) = doc.(f);
    end
end
blk = view;
end
