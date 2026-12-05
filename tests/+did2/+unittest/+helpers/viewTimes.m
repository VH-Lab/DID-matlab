function docs = viewTimes(docs)
%VIEWTIMES Migrated documents as structs, each time read as today's shape.
%
%   DOCS = did2.unittest.helpers.viewTimes(DOCS) takes a cell of documents
%   (did2.document objects or structs) and returns structs. On a schema that
%   declares the time model (did2.convert.timeModel; did-schema #306, #449)
%   every `time_reference` is read through did2.convert.roundtrip.timeReferenceView,
%   the round trip's tested reader of both shapes (DID-matlab #575): its
%   `referent_id` is the origin or frame, its clock the v1 clock its origin
%   and owner name, its ids kept. did-schema `main` declares the time model
%   (DID-matlab #608 removed the branch for a schema without it).
%
%   For a test whose subject is not the time's shape (which epoch a statement
%   is anchored at, how many times an epoch gets): the same assertions then
%   check both shapes. Pair it with did2.unittest.helpers.verifyTimesWritten,
%   which checks that the time model's schema got the new class and no
%   retired one.
docs = cellfun(@asStruct, docs, 'UniformOutput', false);
docs = did2.convert.roundtrip.timeReferenceView(docs, docs);
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.toStruct();
else
    s = d;
end
end
