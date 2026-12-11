function t = jTechniqueTerm(family, fallback)
%JTECHNIQUETERM The calculation's `method.term`: the fitting or estimation
%   technique of a named calculator, when the term registry holds it.
%
%   T = jTechniqueTerm(FAMILY, FALLBACK). [calculator provenance is software
%   and technique] (Decided by Jess Haley, 2026-12-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/
%   did-schema#535): a calculation records its technique by `method.term`
%   ("double Gaussian fit", "Naka-Rushton fit"), its program by
%   `software_id` and its settings in `method.parameters`. The technique
%   terms are on the term sheet as Proposed (not decided): staged rows of
%   the registry, named and with no node yet. T is the registry's term for
%   FAMILY's technique (with its node once one is decided), and FALLBACK
%   (the general term written before) when FAMILY has no technique of its
%   own (sf, tf, the raw tuning curve: several models, or no fit) or the
%   registry in use does not hold it (did-schema `main`).
%
%     oridir           double Gaussian fit
%     speed            Priebe speed tuning fit
%     rf               Hartley reverse correlation
%   HELD (2026-12-11): contrast and csf write no technique term of their own
%   (FALLBACK, the general term, as before). Whether a Naka-Rushton variant
%   (RB / RBN / RBNS) is a technique term conflicts with [Naka-Rushton is one
%   function], which records the variants in each fit's constraints; the team
%   resolves it first.

arguments
    family (1,:) char
    fallback struct
end
t = fallback;
switch family
    case 'oridir'
        name = 'double Gaussian fit';
    case 'speed'
        name = 'Priebe speed tuning fit';
    case 'rf'
        name = 'Hartley reverse correlation';
    otherwise
        return;
end
try
    ix = did2.schema.termIndex();
catch
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present ...
        || ~isKey(ix.byName, did2.schema.termNameKey(name))
    return;
end
t = did2.convert.registeredTerm('', name);
end
