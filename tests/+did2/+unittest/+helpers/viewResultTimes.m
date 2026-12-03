function result = viewResultTimes(result)
%VIEWRESULTTIMES A migration result whose times read as today's shape.
%
%   RESULT = did2.unittest.helpers.viewResultTimes(RESULT) takes a migration
%   result (a struct with `migrated`, a cell of did2.document) and, when the
%   loaded schema declares the time model (did2.convert.timeModel;
%   did-schema #306, #449):
%     1. errors (did2:unittest:retiredTimeClass) if any migrated document is a
%        relative_time_reference or absolute_time_reference, classes that
%        schema retires (Decided by Jess Haley, 2026-12-02, [old time classes
%        retire as the new value lands]; [each time writer writes the new
%        shape]): the writers must have written `time_reference`;
%     2. replaces every `time_reference` with its reading as today's shape,
%        by did2.convert.roundtrip.timeReferenceView (the round trip's tested
%        reader of both shapes, DID-matlab #575), ids kept, as did2.document.
%   On today's schema RESULT is returned unchanged.
%
%   For test files whose subject is a migration pass, not the time's shape
%   (which epoch a statement is anchored at, how many times an epoch gets):
%   their assertions, written against today's shape, then check what the
%   writers write on either schema. A time the view cannot place on a v1
%   clock stays a `time_reference`, so an assertion about it fails rather
%   than passes.
if ~did2.convert.timeModel() || ~isstruct(result) || ~isfield(result, 'migrated')
    return;
end
docs = cellfun(@asStruct, result.migrated, 'UniformOutput', false);
names = cellfun(@className, docs, 'UniformOutput', false);
retired = ismember(names, {'relative_time_reference', 'absolute_time_reference'});
if any(retired)
    error('did2:unittest:retiredTimeClass', ...
        ['the time model''s schema: the migration wrote %d document(s) of a retired ' ...
         'time class (%s); its writers write time_reference.'], ...
        nnz(retired), strjoin(unique(names(retired)), ', '));
end
docs = did2.convert.roundtrip.timeReferenceView(docs, docs);
result.migrated = cellfun(@(d) did2.document(d), docs, 'UniformOutput', false);
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.toStruct();
else
    s = d;
end
end

function n = className(d)
n = '';
if isstruct(d) && isfield(d, 'document_class') && isfield(d.document_class, 'class_name')
    n = char(d.document_class.class_name);
end
end
