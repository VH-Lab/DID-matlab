function [v1, spec] = daqreader_ndr(bodies, ctx)
%DAQREADER_NDR Rebuild a v1 `daqreader_ndr` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqreader_ndr(BODIES). V1 is the NDR
%   reader in NDI's v1 shape (daqreader_ndr.json + daqreader.json + base.json
%   at the locked NDI-matlab `main`, 3cb19a8, as +daq/+reader/+mfdaq/ndr.m and
%   +daq/+reader/+image/ndr.m newdocument write it). The migrator de-encodes it
%   onto the daqreader and hands it on, so BODIES holds the
%   `acquisition_reader` and its `software` entity:
%
%     base.id, session_id, datestamp        the acquisition_reader's
%     base.name                             '' (the writers set none)
%     daqreader.ndi_daqreader_class         the software entity's name
%     daqreader_ndr.ndr_reader_string       acquisition_reader.reader_string
%                                           (else the reader string of a
%                                           `format` term, a fallback)
%     daqreader_ndr.ndi_daqreader_ndr_class the software entity's name again:
%                                           the migrator converts only a
%                                           document where the two are equal
%                                           (carry-017 otherwise; [restated
%                                           values checked])
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.daqreader_ndr.

arguments
    bodies cell
    ctx = []
end

spec = emptySpec();
v1 = struct();
% once rigs are stated (did2.convert.rigsAreStated) the reader became its
% rig's recorded-data format assertion ([rig v1 ids by own file; syncgraph
% rebuilt] (1), Jess Haley, 2026-12-11): the reader string is restored as the
% canonical NDR nickname of that format ([reader nickname spelling not kept],
% Jess Haley, 2026-12-10: "the round trip restores a canonical nickname")
if ~any(cellfun(@(b) strcmp(classNameOf(b), 'acquisition_reader'), bodies)) ...
        && did2.convert.rigsAreStated()
    [v1, spec] = statedRigInverse('daqreader', bodies, ctx);
    if isempty(fieldnames(v1))
        return;
    end
    v1.document_class = struct('class_name', 'daqreader_ndr');
    v1.daqreader_ndr = struct('ndr_reader_string', canonicalNickname(bodies), ...
        'ndi_daqreader_ndr_class', '');
    return;
end
[doc, ~, swName, spec] = daqParts(bodies, 'acquisition_reader', spec);
if isempty(doc)
    return;
end
blk = ownBlockOf(doc, 'acquisition_reader');
spec.unplaced = [spec.unplaced, others(blk, {'reader_string', 'format'}, 'acquisition_reader')];
% either field ([field renames for consistency], did-schema #414): the char
% `reader_string` (what the migrator writes, on every schema), or, as a
% fallback for a document that holds one, a `format` term, mapped back by
% did2.convert.readerFormat (by node first)
rs = fieldText(blk, 'reader_string');
if isempty(rs) && isstruct(blk) && isscalar(blk) && isfield(blk, 'format') ...
        && ~isempty(blk.format)
    [rs, known] = did2.convert.readerFormat('toReaderString', blk.format);
    if ~known
        spec.unplaced{end+1} = 'acquisition_reader.format: a term with no NDR reader string';
    end
end
base = rebuildBase(doc);
v1.document_class = struct('class_name', 'daqreader_ndr');
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
v1.daqreader = struct('ndi_daqreader_class', swName);
v1.daqreader_ndr = struct('ndr_reader_string', rs, ...
    'ndi_daqreader_ndr_class', swName);
end

function n = canonicalNickname(bodies)
% the canonical NDR reader nickname of the reader's format (NDR-matlab's
% reader for that format): the Intan RHD format is read by NDR 'intan', the
% Dabrowska lab MAT layout by NDR 'dabrowska' ([PRED rigs settled] (2), [image
% formats are the EDAM rows; Dab MAT layout] (2))
n = '';
for k = 1:numel(bodies)
    txt = jsonencode(bodies{k});
    if contains(txt, 'EMPTY:0000549')
        n = 'intan';
        return;
    elseif contains(txt, 'EMPTY:0000556')
        n = 'dabrowska';
        return;
    end
end
end
