function [v1, spec] = daqreader(bodies, ctx)
%DAQREADER Rebuild a v1 `daqreader` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqreader(BODIES). V1 is the reader in
%   NDI's v1 shape (daqreader.json + base.json at the locked NDI-matlab
%   `main`, 3cb19a8, as +ndi/+daq/reader.m newdocument writes it). BODIES holds
%   the `acquisition_reader` and its `software` entity:
%
%     base.id, session_id, datestamp  the acquisition_reader's
%     base.name                       '' (the writer sets none)
%     daqreader.ndi_daqreader_class   the software entity's name
%     daqreader.reader_string         acquisition_reader.reader_string, when
%                                     it has one (not a template field; only a
%                                     de-encoded daqreader_ndr states one);
%                                     else the reader string of a `format`
%                                     term (a fallback)
%
%   Or the pass-1 passthrough (a reader with nothing to declare), its outbound
%   renames undone.
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.daqreader,
%            did2.convert.roundtrip.daqreader_ndr.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqreader';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% once rigs are stated (did2.convert.rigsAreStated) the daqreader became
% the epoch file format assertion that keeps its id ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
if ~any(cellfun(@(b) strcmp(classNameOf(b), 'acquisition_reader'), bodies)) && did2.convert.rigsAreStated()
    [v1, spec] = statedRigInverse('daqreader', bodies, ctx);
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
v1.document_class = struct('class_name', CLASS);
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
v1.daqreader = struct('ndi_daqreader_class', swName);
if ~isempty(rs)
    v1.daqreader.reader_string = rs;
end
end
