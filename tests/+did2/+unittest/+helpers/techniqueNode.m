function [node, name] = techniqueNode(family, fallbackNode)
%TECHNIQUENODE The `method.term` node (and name) a calculation of FAMILY is
%   expected to carry on the schema in use.
%
%   [NODE, NAME] = did2.unittest.helpers.techniqueNode(FAMILY, FALLBACKNODE).
%   [calculator provenance is software and technique] (Decided by Jess Haley,
%   2026-12-11, did-schema did_v2_go_forward_class_audit.md): a named
%   calculator's technique is its `method.term`, once the term registry holds
%   it (staged, Proposed (not decided): named, no node yet). NODE/NAME are
%   that registered term's ('' node while it is staged) when the registry in
%   use holds the technique of FAMILY ('oridir' double Gaussian fit,
%   'contrast' / 'csf' Naka-Rushton fit, 'speed' Priebe speed tuning fit,
%   'rf' Hartley reverse correlation); else FALLBACKNODE and '' (the general
%   term written before: did-schema `main`).
node = fallbackNode;
name = '';
switch family
    case 'oridir'
        t = 'double Gaussian fit';
    case {'contrast', 'csf'}
        t = 'Naka-Rushton fit';
    case 'speed'
        t = 'Priebe speed tuning fit';
    case 'rf'
        t = 'Hartley reverse correlation';
    otherwise
        return;
end
ix = did2.schema.termIndex();
key = did2.schema.termNameKey(t);
if ix.present && isKey(ix.byName, key)
    e = ix.byName(key);
    node = char(e.node);
    name = char(e.name);
end
end
