function bodies = jRigSuccessor(preBody, src, className)
%JRIGSUCCESSOR The format assertion a v1 navigator, reader or metadata reader becomes.
%
%   BODIES = jRigSuccessor(PREBODY, SRC, CLASSNAME), on a schema that retires
%   the configuration classes (did2.convert.rigsAreStated), is the one "epoch
%   file format" assertion about the rig's device that keeps the v1 id of
%   PREBODY, a v1 `filenavigator`, `daqreader` or `daqmetadatareader`
%   (CLASSNAME), as did2.convert.rigPlan places it:
%     [rig v1 ids by own file; syncgraph rebuilt] (1) (did-schema
%     did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "a v1
%     `daqreader`'s id goes to the rig's recorded-data epoch file format
%     assertion; a v1 `filenavigator`'s id goes to the format assertion of its
%     probe-map file"; [rig v1 ids go to their assertions]: "the
%     `daqmetadatareader` id goes to the format assertion of the file it
%     reads".
%   The rig's device is the daqsystem that names PREBODY (its id is the
%   device's). The document is carried whole as v1 (SRC, with a note) when no
%   daqsystem of the batch names it, when that daqsystem is carried (no name,
%   or no navigator in the batch), or when its id has no place
%   (rig_v1_id_not_placed). A metadata reader whose id a decision lets go
%   (the RayoLabStims reader, [PRED rigs settled] (1)) is passed through
%   unchanged: did2.convert.resolveClockAlignment lists it as not migrated.
%
%   See also did2.convert.rigPlan, jRigFormatAssertion.

id = char(did2.document.idOf(preBody));
sysId = did2.convert.rigFileKinds('systemOf', id);
if isempty(sysId)
    bodies = carry(src, className, ['[carry-213] malformed: no v1 daqsystem of the batch names it, so it has ' ...
        'no rig device to state its file format about ([DAQ setup is statements about the rig])']);
    return;
end
P = did2.convert.rigPlan(sysId);
if ~P.found || isempty(P.name)
    bodies = carry(src, className, sprintf(['[carry-064] its rig %s is carried whole as v1 (no name, ' ...
        'or no navigator in the batch), so it is too'], sysId));
    return;
end
if any(strcmp({P.released.id}, id))
    r = P.released(strcmp({P.released.id}, id));
    did2.convert.reportNote('rig_v1_id_released', className, id, r(1).why);
    bodies = {src};
    return;
end
k = find(strcmp({P.kinds.id}, id), 1);
if isempty(k)
    why = 'no stated kind of its rig''s files takes its id';
    u = P.unplaced(strcmp({P.unplaced.id}, id));
    if ~isempty(u); why = u(1).why; end
    did2.convert.reportNote('rig_v1_id_not_placed', className, id, why);
    bodies = carry(src, className, ['[carry-213] malformed: its id has no place among its rig''s file format ' ...
        'assertions: ' why]);
    return;
end
bodies = {jRigFormatAssertion(preBody, P.device_id, P.kinds(k), id)};
end

function bodies = carry(src, className, why)
% carry-register: carry-064 carry-213 (its rig carried; no rig places its id)
did2.convert.reportNote('carried_as_v1', className, jCarryId(src), why);
bodies = {src};
end
