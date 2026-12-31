function t = registeredTerm(node, name, within)
%REGISTEREDTERM A term as the schema's term registry writes it (tenet T19).
%
%   T = did2.convert.registeredTerm(NODE, NAME). The name a migrator writes for
%   a registered term is the REGISTRY'S LABEL, not the migrator's spelling: a
%   NODE the registry holds returns {its node, its registered name} (so
%   'NCIT:C16608' 'gene expression' becomes 'Gene Expression'); with no NODE,
%   a NAME the registry holds (ignoring case) returns that registered term; any
%   other term is returned as given, {NODE, NAME}. A schema with no registry
%   (did-schema main) changes nothing. The same rule as NDI's import
%   (ndi.setup.V2.registeredTerm).
%
%   T = did2.convert.registeredTerm('', NAME, WITHIN) looks NAME up within a
%   value list: WITHIN is the nodes the field allows (a cellstr, or a struct
%   array of terms), and only a registered term of that name WITHIN holds is
%   returned. Two registered terms may share a name when no one value list
%   holds both ([one name per term, per value list], Jess Haley, 2026-12-31;
%   VH-Lab/DID-matlab#785). A NAME several registered terms share, with no
%   WITHIN that tells them apart, is refused, never resolved to one of them:
%   did2:schema:ambiguousTermName, "the name X names several terms (nodes
%   ...); give the node" (did2.schema.termByName).

arguments
    node {mustBeText} = ''
    name {mustBeText} = ''
    within = {}   % the nodes the field's value list allows; {} = no context
end

node = strtrim(char(node));
name = strtrim(char(name));
t = struct('node', node, 'name', name);
try
    ix = did2.schema.termIndex();
catch
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
if ~isempty(node)
    key = did2.schema.curieKey(node);
    if isKey(ix.byNode, key)
        e = ix.byNode(key);
        t = struct('node', char(e.node), 'name', char(e.name));
    end
elseif ~isempty(name)
    e = did2.schema.termByName(ix, name, within);   % refuses a shared name
    if ~isempty(e)
        t = struct('node', char(e.node), 'name', char(e.name));
    end
end
end
