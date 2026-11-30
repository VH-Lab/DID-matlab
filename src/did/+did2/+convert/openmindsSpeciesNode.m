function node = openmindsSpeciesNode(node, openmindsType)
%OPENMINDSSPECIESNODE A v1 openMINDS Species' ontology identifier as a node:
%   a bare taxon number is read as NCBITaxon.
%
%   NODE = did2.convert.openmindsSpeciesNode(NODE, OPENMINDSTYPE) is
%   'NCBITaxon:<digits>' when OPENMINDSTYPE names the openMINDS `Species` type
%   (an IRI or identifier whose last segment is `Species`, ignoring case, e.g.
%   https://openminds.om-i.org/types/Species) and NODE is a bare number
%   (digits only, edge blanks aside). Otherwise NODE is returned unchanged:
%   an identifier that already names a prefix (e.g. 'NCBITaxon:9669'), one
%   that is not all digits, or the identifier of any other openMINDS type.
%
%   WHY. Decided by Jess Haley, 2026-11-30 [bare taxon number read as
%   NCBITaxon] (did-schema did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#378 item (i) D1): Soph's openMINDS
%   Species states its ontology identifier as "9669", a bare NCBI Taxonomy
%   number (the domestic ferret, NCBITaxon:9669 "Mustela putorius furo",
%   registered by [common species registered], Jess Haley, 2026-11-06). The
%   migrator reads a bare-digit openMINDS Species identifier as
%   `NCBITaxon:<digits>`, so the term is the registered one (it was built
%   with node "9669", which the registry does not hold: Soph 5-6 per shard,
%   Soph run 45943752706).
%
%   Used by did2.convert.migrators_j.openminds_subject (the node it writes)
%   and did2.convert.roundtrip.openminds_subject (which reads the v1 bare
%   number as that node).

arguments
    node {mustBeText}
    openmindsType {mustBeText} = ''
end

node = char(node);
s = strtrim(node);
if isempty(s) || isempty(regexp(s, '^\d+$', 'once'))
    return;
end
t = strtrim(char(openmindsType));
parts = strsplit(t, {'/', '#', ':'});
parts = parts(~cellfun('isempty', parts));
if isempty(parts) || ~strcmpi(parts{end}, 'Species')
    return;
end
node = ['NCBITaxon:' s];
end
