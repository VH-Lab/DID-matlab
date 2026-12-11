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

% [DAQ setup is statements about the rig] (Decided by Jess Haley,
% 2026-12-10; did-schema#414): a rig written as its device and assertions
% about it is read back by rigInverse; the configuration classes below.
[v1, spec, isRig] = rigInverse('daqreader_ndr', bodies, ctx);
if isRig
    return;
end

spec = emptySpec();
v1 = struct();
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
