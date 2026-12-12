function [node, name] = techniqueNode(family, fallbackNode)
%TECHNIQUENODE The `method.term` node (and name) a calculation of FAMILY is
%   expected to carry on the schema in use.
%
%   [NODE, NAME] = did2.unittest.helpers.techniqueNode(FAMILY, FALLBACKNODE).
%   [fitting calculators use curve fitting] (Decided by Jess Haley,
%   2026-12-11, did-schema did_v2_go_forward_class_audit.md): every fitting
%   calculator ('oridir', 'contrast', 'sf', 'tf', 'speed', 'csf') writes
%   OBI:0200072. [Hartley is reverse correlation] (the same day): 'rf' writes
%   wikidata:Q104861664 once the registry in use holds it; else FALLBACKNODE
%   and '' (the general term written before: did-schema `main`).
node = fallbackNode;
name = '';
switch family
    case {'oridir', 'contrast', 'sf', 'tf', 'speed', 'csf'}
        node = 'OBI:0200072';
    case 'rf'
        ix = did2.schema.termIndex();
        key = did2.schema.curieKey('wikidata:Q104861664');
        if ix.present && isKey(ix.byNode, key)
            e = ix.byNode(key);
            node = char(e.node);
            name = char(e.name);
        end
end
end
