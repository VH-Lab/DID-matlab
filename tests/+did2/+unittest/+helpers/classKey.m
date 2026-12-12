function name = classKey(doc)
%CLASSKEY The name a test switches on for a did-schema #88 document.
%
%   NAME = did2.unittest.helpers.classKey(DOC) takes a did2.document or a body
%   struct and returns:
%
%     a statement   (observation / assertion / manipulation / calculation plus
%                   ONE value-kind mixin)      -> '<direction>+<kind>', e.g.
%                   'observation+score': the direction and the value kind,
%                   both asserted (did-schema #88; never a joined leaf name)
%     a named calculator ('tuning_curve_calculation', ...) -> its class name
%     an `entity`   -> its type's handle, by node (did2.build.vocabularyHandle):
%                   'organism', 'epoch' (stored "recording epoch"), 'software'
%     anything else -> document_class.class_name
%
%   A document that names a joined '<kind>_<direction>' class is NOT
%   normalised: it answers that raw class name, so a test asserting
%   '<direction>+<kind>' FAILS on an emitter that still writes the old form
%   (the guard over the source is testNoOldLeafNames).
if isa(doc, 'did2.document')
    doc = doc.toStruct();
end
name = '';
if ~isstruct(doc) || ~isfield(doc, 'document_class')
    return;
end
name = char(doc.document_class.class_name);
% either layout and either name: `entity.type` nested, `entity_type` once
% did-schema switches (#414, [timestamps, entity_type and text_kind])
et = did2.document.entityTypeOf(doc);
if strcmp(name, 'entity') && isstruct(et) && isscalar(et) ...
        && isfield(et, 'name') && ~isempty(et.name)
    % by node: the stored name is the ontology label ("recording epoch",
    % "Data Set"; did-schema [vocabulary nodes] L1, L2), the key the handle
    name = did2.build.vocabularyHandle('entity_type', et);
    return;
end
if any(strcmp(name, {'observation', 'assertion', 'manipulation', 'calculation'}))
    [direction, kind] = did2.convert.statementKind(doc);
    if ~isempty(kind)
        name = [direction '+' kind];
    end
end
end
