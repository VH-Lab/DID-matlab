function [t, n] = termByExactName(name, ix)
%TERMBYEXACTNAME The one registered term whose name is NAME, exactly.
%
%   [T, N] = did2.convert.termByExactName(NAME, IX). N is the number of
%   registered terms with a node whose registered name is NAME exactly (case,
%   spaces, punctuation and all; surrounding white space aside). When N is 1,
%   T is that term, {node, name} as the registry writes it; otherwise T is
%   empty ([]), so a name two registered terms share, or a name no registered
%   term has exactly, resolves to nothing. A term with no node (a staged term)
%   is not counted: it gives no node to write.
%
%   IX ([] = the shared schema cache's) is a did2.schema.termIndex. A schema
%   with no term registry resolves nothing (N is 0).
%
%   This is how a v1 bath mixture-table chemical written with an empty or
%   prefix-only node (`NCIm:`) is found in the registry
%   (did2.convert.bathTermCorrections 'chemical'). Decided by Jess Haley,
%   2026-12-22 [the Dab vasotocin antagonist is a staged EMPTY term] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#730): "Once
%   registered, those baths migrate." It is stricter than
%   did2.convert.registeredTerm's name lookup (did2.schema.termNameKey, which
%   ignores case and spacing): a name typed with no node is matched only when
%   it is the registered name letter for letter and no other term has it.
%
%   See also did2.convert.bathTermCorrections, did2.schema.termIndex.

arguments
    name {mustBeText}
    ix = []   % a did2.schema.termIndex, or [] for the shared cache's
end

t = [];
n = 0;
name = strtrim(char(name));
if isempty(name)
    return;
end
if isempty(ix)
    try
        ix = did2.schema.termIndex();
    catch
        return;
    end
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
% byNode holds every registered term with a node, once per node
entries = values(ix.byNode);
hit = [];
for k = 1:numel(entries)
    e = entries{k};
    if ~isempty(e.node) && strcmp(e.name, name)
        n = n + 1;
        hit = e;
    end
end
if n == 1
    t = struct('node', char(hit.node), 'name', char(hit.name));
end
end
