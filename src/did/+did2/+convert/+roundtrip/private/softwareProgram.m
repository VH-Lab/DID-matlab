function [name, version, url, used, found] = softwareProgram(bodies, used, componentId, componentName)
%SOFTWAREPROGRAM The program a software component is "part of": v1's
%   `app.name`, `version` and `url` rebuilt from it.
%
%   [NAME, VERSION, URL, USED, FOUND] = softwareProgram(BODIES, USED,
%   COMPONENTID, COMPONENTNAME). [software components are named as their repo
%   calls them] (Decided by Jess Haley, 2026-12-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): the `software_id` entity is
%   the component that ran, named as its repository names it, with a "part
%   of" (BFO:0000050) relation to the `software` entity of its program, which
%   carries the version (IAO:0000129) and the url (global_identifier). FOUND
%   is true when BODIES hold such a relation with COMPONENTID its child and a
%   software entity its parent; NAME is then the v1 name
%   (did2.convert.softwareComponentV1Name of the program and COMPONENTNAME),
%   VERSION the program's version assertion, URL its first global identifier,
%   and USED marks the relation, the program entity and its version
%   assertion. FOUND false changes nothing (a component written before, or a
%   program alone: its own name, version and url are v1's).
name = componentName;
version = '';
url = '';
found = false;
n = numel(bodies);
rel = 0;
programId = '';
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'directed_relation'); continue; end
    child = edgeIds(bodies{k}, 'child_id');
    if ~(isscalar(child) && strcmp(child{1}, componentId)); continue; end
    [node, label] = termParts(getIn(did2.document.blockOf(bodies{k}, 'directed_relation'), 'relation'));
    if sameCurie(node, 'BFO:0000050') || strcmpi(strtrim(char(label)), 'part of')
        parent = edgeIds(bodies{k}, 'parent_id');
        if isscalar(parent)
            rel = k;
            programId = parent{1};
            break;
        end
    end
end
if rel == 0
    return;
end
prog = 0;
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'entity'); continue; end
    if strcmp(char(getIn(did2.document.blockOf(bodies{k}, 'base'), 'id')), programId)
        prog = k;
        break;
    end
end
if prog == 0
    return;
end
ent = did2.document.blockOf(bodies{prog}, 'entity');
program = fieldText(ent, 'name');
g = getRenamed(ent, 'global_identifier');
if iscell(g) && ~isempty(g); g = g{1}; end
if ischar(g) || (isstring(g) && isscalar(g))
    url = char(g);
end
used(rel) = true;
used(prog) = true;
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'assertion'); continue; end
    [~, variable] = termParts(getIn(did2.document.blockOf(bodies{k}, 'statement'), 'variable'));
    owner = edgeIds(bodies{k}, 'entity_id');
    if strcmpi(variable, 'version number') && isscalar(owner) && strcmp(owner{1}, programId)
        version = char(getIn(kindCellOf(bodies{k}, 'text'), 'text'));
        used(k) = true;
        break;
    end
end
name = did2.convert.softwareComponentV1Name(program, componentName);
found = true;
end
