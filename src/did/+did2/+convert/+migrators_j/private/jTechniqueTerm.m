function t = jTechniqueTerm(family, fallback)
%JTECHNIQUETERM The calculation's `method.term`: the technique of a named
%   calculator.
%
%   T = jTechniqueTerm(FAMILY, FALLBACK).
%   [fitting calculators use curve fitting] (Decided by Jess Haley,
%   2026-12-11, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#535): a fitting calculator's
%   `method.term` is OBI:0200072 "curve fitting data transformation"; each
%   fit's `model` names its function and its `constraints` its variant
%   ([Naka-Rushton is one function]). No technique term is minted for a fit
%   (the staged 'double Gaussian fit' / 'Priebe speed tuning fit' lookups are
%   gone), and no Naka-Rushton variant is written in `method.term` (that part
%   of [contrast fits name their frequency] is withdrawn).
%   [Hartley is reverse correlation] (the same day): the Hartley
%   calculation's `method.term` is wikidata:Q104861664 "reverse correlation
%   technique", the general technique; the class says it is Hartley.
%
%     oridir, contrast, sf, tf, speed, csf   OBI:0200072
%     rf                                     wikidata:Q104861664, once the
%                                            term registry in use holds it
%                                            (else FALLBACK: did-schema main)
%     anything else (the raw tuning curve)   FALLBACK

arguments
    family (1,:) char
    fallback struct
end
t = fallback;
switch family
    case {'oridir', 'contrast', 'sf', 'tf', 'speed', 'csf'}
        t = did2.convert.registeredTerm('OBI:0200072', 'curve fitting data transformation');
    case 'rf'
        node = 'wikidata:Q104861664';
        try
            ix = did2.schema.termIndex();
        catch
            return;
        end
        if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present ...
                || ~isKey(ix.byNode, did2.schema.curieKey(node))
            return;
        end
        t = did2.convert.registeredTerm(node, 'reverse correlation technique');
end
end
