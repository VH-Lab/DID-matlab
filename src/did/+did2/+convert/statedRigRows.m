function rigs = statedRigRows(batchResult, docIds)
%STATEDRIGROWS The converted rigs, each standing in for its configuration.
%
%   Once rigs are stated (did2.convert.rigsAreStated; did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ setup is
%   statements about the rig], 2026-12-11 [rig v1 ids go to their
%   assertions]) a v1 daqsystem becomes its device entity, keeping the
%   daqsystem's id; no `acquisition_configuration` names its navigator,
%   reader, metadata readers and device. A batch pass (did2.convert.
%   resolveEpochProbemap, did2.convert.epochMint) reads them from the rig
%   plans (did2.convert.rigPlans of BATCHRESULT, or of the index when BATCHRESULT is
%   []): one row per plan whose device is in the batch (DOCIDS), with fields
%   device_id, session_id, name, navigator_id, reader_id and
%   metadata_reader_ids. Empty when rigs are not stated. DOCIDS is a cell of
%   the batch's document ids ([] reads every plan whose rig was found).
%
%   RIGS = did2.convert.statedRigRows(BATCHRESULT, DOCIDS)
%
%   See also did2.convert.rigPlans, did2.convert.rigsAreStated.
rigs = struct('device_id', {}, 'session_id', {}, 'name', {}, 'navigator_id', {}, ...
    'reader_id', {}, 'metadata_reader_ids', {}, 'system_class', {});
if ~did2.convert.rigsAreStated()
    return;
end
if isempty(batchResult)
    plans = did2.convert.rigPlans();
else
    plans = did2.convert.rigPlans(batchResult);
end
have = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(docIds)
    if ~isempty(docIds{k}); have(char(docIds{k})) = true; end
end
for p = 1:numel(plans)
    P = plans(p);
    if ~P.found || isempty(P.name) || (~isempty(docIds) && ~isKey(have, P.device_id))
        continue;
    end
    sysClass = '';
    if isfield(P, 'system_class')
        sysClass = P.system_class;
    end
    rigs(end+1) = struct('device_id', P.device_id, 'session_id', P.session_id, ...
        'name', P.name, 'navigator_id', P.navigator_id, 'reader_id', P.reader_id, ...
        'metadata_reader_ids', {P.metadata_reader_ids}, 'system_class', sysClass); %#ok<AGROW>
end
end
