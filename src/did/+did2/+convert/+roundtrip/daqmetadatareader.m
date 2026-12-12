function [v1, spec] = daqmetadatareader(bodies, ctx)
%DAQMETADATAREADER Rebuild a v1 `daqmetadatareader` from what the migration
%   made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqmetadatareader(BODIES). V1 is the
%   metadata reader in NDI's v1 shape (daqmetadatareader.json + base.json at
%   the locked NDI-matlab `main`, 3cb19a8, as +ndi/+daq/metadatareader.m
%   newdocument writes it). BODIES holds the `epoch_parameter_reader` and its
%   `software` entity:
%
%     base.id, session_id, datestamp  the epoch_parameter_reader's
%     base.name                       '' (the writer sets none)
%     ndi_daqmetadatareader_class     the software entity's name
%     tab_separated_file_parameter    file_regex, or the one entry of
%                                     file_patterns (a flat schema)
%
%   Or the pass-1 passthrough (a reader with nothing to declare), its outbound
%   renames undone.
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.daqmetadatareader.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqmetadatareader';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% once rigs are stated (did2.convert.rigsAreStated) the daqmetadatareader became
% the epoch file format assertion that keeps its id ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
if ~any(cellfun(@(b) strcmp(classNameOf(b), 'epoch_parameter_reader'), bodies)) && did2.convert.rigsAreStated()
    [v1, spec] = statedRigInverse('daqmetadatareader', bodies, ctx);
    return;
end
[doc, ~, swName, spec] = daqParts(bodies, 'epoch_parameter_reader', spec);
if isempty(doc)
    return;
end
blk = ownBlockOf(doc, 'epoch_parameter_reader');
spec.unplaced = [spec.unplaced, others(blk, {'file_regex', 'file_patterns'}, 'epoch_parameter_reader')];
% either name ([field renames for consistency], did-schema #414): `file_regex`
% the char, or `file_patterns` the one-entry list the migrator writes from it
pattern = fieldText(blk, 'file_regex');
if isstruct(blk) && isscalar(blk) && isfield(blk, 'file_patterns')
    fp = blk.file_patterns;
    if ischar(fp) || (isstring(fp) && isscalar(fp))
        fp = {char(fp)};
    end
    if iscell(fp) && isscalar(fp)
        pattern = char(fp{1});
    elseif ~isempty(fp)
        spec.unplaced{end+1} = sprintf( ...
            'epoch_parameter_reader.file_patterns: %d entries; the v1 field holds one', numel(fp));
    end
end
base = rebuildBase(doc);
v1.document_class = struct('class_name', CLASS);
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', swName, ...
    'tab_separated_file_parameter', pattern);
end
