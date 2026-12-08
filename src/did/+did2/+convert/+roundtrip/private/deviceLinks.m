function ids = deviceLinks(ctx, id)
%DEVICELINKS The ids of the documents of a batch index (batchContext) that
%   make the device ID an element by its links ('' cell when none, or when
%   CTX is empty).
%
%   The link test of NDI-matlab's reader (src/ndi/+ndi/+vintage/
%   linkedElements.m, probeLinks), Decided by Jess Haley, 2026-11-10
%   [element recognised by its links], and 2026-11-30 [any instrument is a
%   link] (did-schema docs/plans/did_v2_go_forward_class_audit.md): a
%   `device` entity is a probe when
%     - ANY statement names it as its `instrument_id`: an interaction of any
%       direction (a recording or other observation, a manipulation, a
%       calculation, a named calculator), whether or not its time is on an
%       epoch. There is no epoch condition: [any instrument is a link]
%       replaces the epoch condition of [instrument of an epoch interaction
%       is a link] (2026-11-26) and the separate recording-observation rule;
%       or
%     - a directed_relation `connected to` (RO:0002170, compared by node)
%       names it as its child (`child_id`, or the earlier `child`): its
%       wiring; or
%     - a document carried whole as v1 (stamped 'did_v1',
%       did2.schema.isV1Stamp with 'Explicit', true) names it by any of its
%       v1 edges but `session_id`: Decided by Jess Haley, 2026-11-30 [a
%       carried v1 document naming a device is a link]. A v1
%       stimulus_presentation names its stimulator by `stimulus_element_id`
%       (NDI-matlab origin/main +ndi/+app/+stimulus/decoder.m and the
%       stimulus_presentation template); 20211116 carries all 11 of its
%       presentations ([presentation clock read from its time file]). In
%       this batch, before NDI's second pass, a document pass 1 hands on
%       stamped 'did_v1' (a stimulus_presentation) is read the same way: NDI
%       either carries it, and it is this link there, or converts it to a
%       statement naming the same device as its instrument.
%   A device named by no statement, no wiring and no carried v1 document is
%   still a device, not an element: Decided by Jess Haley, 2026-11-11
%   [unlinked device is not an element].
%
%   See also did2.convert.roundtrip.element, did2.convert.roundtrip.wholeBatch.
ids = {};
for k = ctxReferrers(ctx, id)
    b = ctx.docs{k};
    cn = classNameOf(b);
    if strcmp(cn, 'directed_relation')
        [node, ~] = termParts(getIn(did2.document.blockOf(b, 'directed_relation'), 'relation'));
        if sameCurie(node, 'RO:0002170') && ...
                (any(strcmp(edgeIds(b, 'child_id'), id)) || any(strcmp(edgeIds(b, 'child'), id)))
            ids{end+1} = idOfDoc(b); %#ok<AGROW>
        end
    elseif isInteraction(b, cn) && any(strcmp(edgeIds(b, 'instrument_id'), id))
        ids{end+1} = idOfDoc(b); %#ok<AGROW>
    elseif isstruct(b) && did2.schema.isV1Stamp(b, 'Explicit', true)
        % ctxReferrers already holds only the documents with an edge but
        % session_id naming ID ([a carried v1 document naming a device is
        % a link])
        ids{end+1} = idOfDoc(b); %#ok<AGROW>
    end
end
end

function tf = isInteraction(b, cn)
% B is a statement of an interaction direction: its class is one, or its
% document_class.superclasses (the full chain did2.build writes) lists
% `interaction` (a named calculator, or a value-kind leaf)
tf = any(strcmp(cn, {'interaction', 'observation', 'manipulation', 'calculation'}));
if tf
    return;
end
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'superclasses')
    sc = b.document_class.superclasses;
    if isstruct(sc)
        sc = num2cell(sc);
    end
    if ~iscell(sc)
        return;
    end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name') && ...
                strcmp(char(sc{k}.class_name), 'interaction')
            tf = true;
            return;
        end
    end
end
end

function id = idOfDoc(b)
id = '';
if ~isempty(did2.document.idOf(b))
    id = char(did2.document.idOf(b));
end
end
