function tf = isSortedUnitEntity(body)
%ISSORTEDUNITENTITY Is BODY the entity of a sorted unit?
%
%   TF = did2.convert.isSortedUnitEntity(BODY). BODY is a document struct (or
%   [], false). TF is true for an `entity` whose type is cell (CL:0000000, a
%   single unit) or Group (NCIT:C43359, a multi-unit), by node; a type
%   written with no node is read by its registered name, `cell` or `Group`.
%   Those are the two types +migrators_j/element.m writes for a v1 `spikes`
%   element, by its sorting run's label ([element types batch 1] ..
%   [element types batch 4], [sorter labels map], Jess Haley, 2026-10-27 and
%   2026-10-30, did-schema did_v2_go_forward_class_audit.md), and the ones
%   did2.convert.resolveEpochProbemap reads as a unit (unitTypeById).
%
%   Read by did2.convert.isSpikeTimesObservation: [spike times share one
%   variable, the subject decides] (Jess Haley, 2026-11-30, same document).
%
%   See also did2.convert.isSpikeTimesObservation.

tf = false;
if ~isstruct(body) || ~isscalar(body) || ~isfield(body, 'document_class') ...
        || ~isstruct(body.document_class) || ~isfield(body.document_class, 'class_name') ...
        || ~strcmp(char(body.document_class.class_name), 'entity')
    return;
end
if ~isfield(body, 'entity') || ~isstruct(body.entity) || ~isscalar(body.entity) ...
        || ~isfield(body.entity, 'type')
    return;
end
t = body.entity.type;
node = '';
name = '';
if isstruct(t) && isscalar(t)
    if isfield(t, 'node') && ~isempty(t.node); node = strtrim(char(t.node)); end
    if isfield(t, 'name') && ~isempty(t.name); name = strtrim(char(t.name)); end
elseif ischar(t) || isstring(t)
    name = strtrim(char(t));
end
if ~isempty(node)
    tf = any(strcmpi(node, {'CL:0000000', 'NCIT:C43359'}));
else
    tf = any(strcmpi(name, {'cell', 'Group'}));
end
end
