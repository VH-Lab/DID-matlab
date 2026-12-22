function out = bathTermCorrections(cmd, node, name)
%BATHTERMCORRECTIONS The two tables a v1 bath mixture table's terms pass through.
%
%   T = did2.convert.bathTermCorrections('chemical', NODE, NAME) is the term a
%   v1 mixture-table chemical {NODE, NAME} is written as: for a v1 NCIm node in
%   the CHEMICALS table below, its ChEBI node under the term registry's name
%   for it (did2.convert.registeredTerm); for a node in the NCIM-ONLY table,
%   that node under the registry's name for it, or, when the registry does not
%   hold it, v1's node and name unchanged; any other chemical as
%   registeredTerm gives it (unchanged when it is not registered, so the term
%   check then refuses it and resolveDeferredBaths carries the bath). A
%   chemical whose NODE is empty or a prefix with no id (`NCIm:`) is, when
%   NAME is a v1 spelling in the NAME CORRECTIONS table below, that row's
%   registered term; otherwise the one registered term whose name is NAME
%   exactly (did2.convert.termByExactName); when no registered term, or more
%   than one, has that name, it is v1's term unchanged, so its bath is carried.
%
%   T = did2.convert.bathTermCorrections('unit', NODE, NAME) is the term a v1
%   mixture-table unit {NODE, NAME} is written as: a pair in the UNITS table
%   below its corrected unit (registeredTerm), any other unit as
%   registeredTerm gives it.
%
%   T = did2.convert.bathTermCorrections('v1chemical', NODE, NAME) and
%   T = did2.convert.bathTermCorrections('v1unit', NODE, NAME) reverse them,
%   for the round trip (did2.convert.roundtrip.stimulus_bath): a v2 term the
%   tables wrote comes back as v1's node and v1's own name (an NCIM-ONLY node
%   keeps its node and gets v1's name back; a NAME CORRECTIONS node gets v1's
%   prefix-only node and v1's spelling back); any other term as given.
%
%   K = did2.convert.bathTermCorrections('chemicalKey', NODE, NAME) and
%   K = did2.convert.bathTermCorrections('unitKey', NODE, NAME) are the forms
%   two mixture rows are compared in (private/sameBathMixture): a chemical's
%   node through the table (so v1's NCIm node and the ChEBI node it is written
%   as compare equal), K.mapped true when the node is one the table names on
%   either side, or an NCIM-ONLY node (its name is then compared by node,
%   [term names compare by node]); an empty or prefix-only NODE whose NAME
%   is one registered term's exact name compares as that term's node (its
%   name still compared, K.mapped false); a NAME CORRECTIONS row (its v1
%   spelling with an empty or prefix-only node, or its registered node)
%   compares as that node with K.mapped true, so v1's spelling and the
%   registered name are one chemical; a unit's {node, name} through the
%   table.
%
%   S = did2.convert.bathTermCorrections('tables') returns the tables, as
%   S.chemicals {v1_node, v1_name, node}, S.ncim_only {node, v1_name},
%   S.name_corrections {v1_node, v1_name, node} and
%   S.units {v1_node, v1_name, node, name}.
%
%   THE CHEMICALS. Decided by Jess Haley, 2026-11-30 [bath chemicals take
%   ChEBI] (did-schema docs/plans/did_v2_go_forward_class_audit.md): "a bath
%   chemical from a v1 mixture table is registered and written under its
%   ChEBI node, its v1 NCIm node kept as the registry row's `equivalent`; a
%   chemical with no ChEBI node ... keeps its NCIm node". The first 11 rows
%   are the Dab chemicals with a ChEBI node, each registered on did-schema
%   main ca0e296b (the census of 2026-11-30, VH-Lab/DID-matlab#486); their v1
%   names are the ones NDI's Dabrowska table writes (dabrowska_mixtures.json).
%   Carbogen is one chemical, CHEBI:757169 ([carbogen is one chemical]).
%   The other 12 (did-schema #536) are every other NCIm chemical of NDI's v1
%   mixture tables at the locked main (dabrowska_mixtures.json,
%   marder_mixtures.json, birren_mixtures.txt) that has a ChEBI node, v1's
%   name as the table writes it: Dab's ascorbic acid, picrotoxin, AP5, CNQX
%   and clozapine N-oxide; Marder's calcium chloride (CHEBI:3312, and
%   magnesium sulfate CHEBI:32599, both named by the decision), magnesium
%   chloride, tetrodotoxin (also Birren's), Tromethamine, tetraethylammonium
%   chloride and maleic acid. Clozapine N-oxide is CHEBI:169893 ([clozapine
%   N-oxide is CHEBI 169893]). The NCIm node of each is its ChEBI row's
%   `equivalent` in did-schema's term registry.
%
%   THE NCIM-ONLY CHEMICALS. The same decision: "a chemical with no ChEBI node
%   (Dab's [Thr4, Gly7]-oxytocin NCIm:C0069860, dCha(4)-argipressin
%   NCIm:C1172904 and the vasopressin analogue NCIm:C0078080 ...) keeps its
%   NCIm node". did-schema registers each under its NCIm node and a name that
%   is not Dab's v1 name (NCIm:C0069860 "oxytocin, Thr(4)-Gly(7)-", ...), so
%   the node is written under the registered name and the round trip gives
%   v1's name back. Marder's crustacean cardioactive peptide (NCIm:C0286028,
%   did-schema #536), named by the decision, is registered under its NCIm
%   name, which is Marder's v1 name. With a registry that does not hold the row (did-schema
%   main before those rows), the chemical is written as v1 gave it, is not
%   registered, and its bath is carried ([bath with an unregistered term carry
%   row], carry-180). The vasotocin antagonist, written with an empty node
%   `NCIm:` ([vasotocin antagonist waits for the Dab import]), is in neither
%   table. Decided by Jess Haley, 2026-12-22 [the Dab vasotocin antagonist is
%   a staged EMPTY term] (VH-Lab/DID-matlab#730): it is registered as a new
%   EMPTY term under its name, and "once registered, those baths migrate": a
%   chemical with an empty or prefix-only node is written as the one
%   registered term whose name is v1's name exactly (termByExactName), and
%   compared under that term's node in the round trip ('chemicalKey'); with
%   no such term, or two, it is v1's term as given and its bath is carried.
%
%   THE NAME CORRECTIONS. Decided by Jess Haley, 2026-12-22 [a v1 misspelling
%   of a registered term is corrected in migration] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#730): the
%   registered term keeps the correct name, and a v1 table's misspelling of it
%   is corrected here, not recorded as a registry synonym. A row is a v1
%   chemical written with an empty or prefix-only node, matched by v1's
%   spelling exactly, and the registered node it is written as. The one row
%   is Dab's vasotocin antagonist: NDI's Dabrowska table
%   (dabrowska_mixtures.json, key OTA) writes it `NCIm:` "d(CH2)5(1), D-Tyr(2),
%   Thr(4), Orn(8), des-Gly-NH2(9)]-Vasotocin trifluoroacetate salt", with no
%   opening bracket; it is registered as EMPTY:0000597 "[d(CH2)5(1), ...]"
%   ([the Dab vasotocin antagonist is a staged EMPTY term], Jess Haley,
%   2026-12-22). A registry that does not hold the node leaves v1's term as
%   given, so the bath is carried (carry-180).
%
%   THE UNITS. Decided by Jess Haley, 2026-11-30 [bath units corrected, not
%   synonyms]: Dab's v1 bath tables give a concentration's unit as
%   `OM:MolarVolumeUnit` "Molar", a class of units, and the pH row's unit as
%   `OM:Acidity` "pH", a quantity; "the migrator writes the unit itself, the
%   registered `om:molar` "molar" and `UO:0000196` "pH" ([pH unit is UO pH]),
%   through a two-row correction table, and the round trip reverses it to
%   rebuild v1's ids. They are not recorded as synonyms or equivalents". A row
%   is the v1 node AND its unit name, ignoring case: OM:MolarVolumeUnit under
%   another name (e.g. "mM") states another unit and is written as given.
%   Decided by Jess Haley, 2026-11-30 [treatment units corrected like baths]:
%   the same unit table applies to a v1 drug treatment's mixture table
%   (migrators_j private/jMixtureTable 'unit'; the round trip
%   did2.convert.roundtrip.treatment_drug 'v1unit'). The CHEMICALS tables are
%   for baths only.

arguments
    cmd (1,:) char
    node = ''
    name = ''
end

% {v1 NCIm node, v1 name (NDI's Dabrowska, Marder or Birren table), ChEBI node}
C = { ...
    'NCIm:C0037494',  'sodium chloride',                         'CHEBI:26710'; ...
    'NCIm:C0032825',  'potassium chloride',                      'CHEBI:32588'; ...
    'NCIm:C0074722',  'sodium bicarbonate',                      'CHEBI:32139'; ...
    'NCIm:C1165377',  'sodium phosphate, monobasic, anhydrous',  'CHEBI:37585'; ...
    'NCIm:C0017725',  'D-glucose',                               'CHEBI:17634'; ...
    'NCIm:C0724622',  'magnesium chloride hexahydrate',          'CHEBI:86345'; ...
    'NCIm:C1098706',  'arginine-vasopressin',                    'CHEBI:34543'; ...
    'NCIm:C0030095',  'oxytocin',                                'CHEBI:7872'; ...
    'NCIm:C0218068',  'relcovaptan',                             'CHEBI:93701'; ...
    'NCIm:C1136571',  'nelivaptan',                              'CHEBI:749076'; ...
    'NCIm:CL1445492', 'carbogen',                                'CHEBI:757169'; ...
    'NCIm:C0003968',  'ascorbic acid',                           'CHEBI:29073'; ...
    'NCIm:C0031890',  'picrotoxin',                              'CHEBI:134126'; ...
    'NCIm:C0045858',  '2-Amino-5-phosphopentanoic acid',         'CHEBI:138644'; ...
    'NCIm:C0099122',  '6-Cyano-7-nitroquinoxaline-2,3-dione',    'CHEBI:34468'; ...
    'NCIm:C0212364',  'clozapine N-oxide',                       'CHEBI:169893'; ...
    'NCIm:C0006686',  'calcium chloride',                        'CHEBI:3312'; ...
    'NCIm:C1572489',  'magnesium sulfate anhydrous',             'CHEBI:32599'; ...
    'NCIm:C0024472',  'magnesium chloride',                      'CHEBI:6636'; ...
    'NCIm:C0039705',  'tetrodotoxin',                            'CHEBI:9506'; ...
    'NCIm:C0041175',  'Tromethamine',                            'CHEBI:9754'; ...
    'NCIm:C0145330',  'Chloride, Tetraethylammonium',            'CHEBI:78161'; ...
    'NCIm:C0220874',  'maleic acid',                             'CHEBI:18300'};
% {NCIm node, v1 name (NDI's Dabrowska or Marder table)}: written under the node, with
% the registry's name for it when the registry holds it
N = { ...
    'NCIm:C0069860', '[Thr4, Gly7]-oxytocin'; ...
    'NCIm:C1172904', 'argipressin, dCha(4)'; ...
    'NCIm:C0078080', 'd(CH2)5(1),Tyr(Me)(2),Arg(8)]-vasopressin'; ...
    'NCIm:C0286028', 'crustacean cardioactive peptide'};
% {v1 node (empty or prefix-only), v1 spelling (exact), the registered node
% written}: [a v1 misspelling of a registered term is corrected in migration]
M = { ...
    'NCIm:', 'd(CH2)5(1), D-Tyr(2), Thr(4), Orn(8), des-Gly-NH2(9)]-Vasotocin trifluoroacetate salt', 'EMPTY:0000597'};
% {v1 node, v1 name, the unit written: node, registered name}
U = { ...
    'OM:MolarVolumeUnit', 'Molar', 'om:molar',   'molar'; ...
    'OM:Acidity',         'pH',    'UO:0000196', 'pH'};

node = strtrim(char(node));
name = strtrim(char(name));
switch cmd
    case 'tables'
        out = struct();
        out.chemicals = struct('v1_node', C(:, 1), 'v1_name', C(:, 2), 'node', C(:, 3));
        out.ncim_only = struct('node', N(:, 1), 'v1_name', N(:, 2));
        out.name_corrections = struct('v1_node', M(:, 1), 'v1_name', M(:, 2), 'node', M(:, 3));
        out.units = struct('v1_node', U(:, 1), 'v1_name', U(:, 2), ...
            'node', U(:, 3), 'name', U(:, 4));
    case 'chemical'
        k = rowOf(C(:, 1), node);
        if k > 0
            out = did2.convert.registeredTerm(C{k, 3}, '');
            if isempty(out.name)
                % a schema whose registry does not hold the row (an older
                % did-schema): the ChEBI node under v1's own name
                out.name = C{k, 2};
            end
        elseif rowOf(N(:, 1), node) > 0
            out = did2.convert.registeredTerm(node, '');
            if isempty(out.name)
                % not registered: v1's term as given, which the term check
                % refuses, so the bath is carried
                out = struct('node', node, 'name', name);
            end
        elseif nameRowOf(M, node, name) > 0
            % a v1 misspelling of a registered term: that term, else v1's term
            % as given (a registry without the row), so the bath is carried
            out = did2.convert.registeredTerm(M{nameRowOf(M, node, name), 3}, '');
            if isempty(out.name)
                out = struct('node', node, 'name', name);
            end
        elseif ~namesANode(node) && ~isempty(name)
            % an empty or prefix-only node (`NCIm:`): the one registered term
            % whose name is v1's name exactly, else v1's term as given, which
            % the term check refuses, so the bath is carried (carry-180)
            out = did2.convert.termByExactName(name);
            if isempty(out)
                out = struct('node', node, 'name', name);
            end
        else
            out = did2.convert.registeredTerm(node, name);
        end
    case 'unit'
        k = unitRowOf(U(:, 1), U(:, 2), node, name);
        if k > 0
            out = did2.convert.registeredTerm(U{k, 3}, U{k, 4});
        else
            out = did2.convert.registeredTerm(node, name);
        end
    case 'v1chemical'
        k = rowOf(C(:, 3), node);
        j = rowOf(N(:, 1), node);
        m = rowOf(M(:, 3), node);
        if k > 0
            out = struct('node', C{k, 1}, 'name', C{k, 2});
        elseif j > 0
            out = struct('node', N{j, 1}, 'name', N{j, 2});
        elseif m > 0
            out = struct('node', M{m, 1}, 'name', M{m, 2});
        else
            out = struct('node', node, 'name', name);
        end
    case 'v1unit'
        k = unitRowOf(U(:, 3), U(:, 4), node, name);
        if k > 0
            out = struct('node', U{k, 1}, 'name', U{k, 2});
        else
            out = struct('node', node, 'name', name);
        end
    case 'chemicalKey'
        k = rowOf(C(:, 1), node);
        if k == 0
            k = rowOf(C(:, 3), node);
        end
        if k > 0
            out = struct('node', keyOf(C{k, 3}), 'mapped', true);
        elseif rowOf(N(:, 1), node) > 0
            out = struct('node', keyOf(node), 'mapped', true);
        elseif nameRowOf(M, node, name) > 0
            out = struct('node', keyOf(M{nameRowOf(M, node, name), 3}), 'mapped', true);
        else
            out = struct('node', keyOf(node), 'mapped', false);
            if ~namesANode(node) && ~isempty(name)
                % an empty or prefix-only node: the node 'chemical' writes for
                % it, its name still compared (it is the registered name)
                t = did2.convert.termByExactName(name);
                if ~isempty(t)
                    out.node = keyOf(t.node);
                end
            end
            % a NAME CORRECTIONS node, however it was reached, is compared by
            % its node: v1's spelling and the registered name are one chemical
            if rowOf(M(:, 3), out.node) > 0
                out.mapped = true;
            end
        end
    case 'unitKey'
        k = unitRowOf(U(:, 1), U(:, 2), node, name);
        if k > 0
            out = struct('node', keyOf(U{k, 3}), 'name', U{k, 4});
        else
            out = struct('node', keyOf(node), 'name', name);
        end
    otherwise
        error('did2:convert:bathTermCorrections:unknownCommand', ...
            'bathTermCorrections: unknown command "%s".', cmd);
end
end

function k = rowOf(nodes, node)
% the row whose node names NODE (compared as CURIE keys); 0 for none. An
% empty node, or a prefix with no id ('NCIm:'), names no row.
k = 0;
if isempty(node) || isempty(regexp(node, ':.+$', 'once'))
    return;
end
key = keyOf(node);
for j = 1:numel(nodes)
    if strcmp(keyOf(nodes{j}), key)
        k = j;
        return;
    end
end
end

function k = nameRowOf(M, node, name)
% the NAME CORRECTIONS row for a chemical with an empty or prefix-only node
% whose name is the row's v1 spelling exactly; 0 for none
k = 0;
if namesANode(node) || isempty(name)
    return;
end
for j = 1:size(M, 1)
    if strcmp(M{j, 2}, name)
        k = j;
        return;
    end
end
end

function tf = namesANode(node)
% false for an empty node or a prefix with no id ('NCIm:')
tf = ~isempty(node) && isempty(regexp(node, '^[^:]*:\s*$', 'once'));
end

function k = unitRowOf(nodes, names, node, name)
% the row whose node names NODE and whose name is NAME (ignoring case)
k = 0;
if isempty(node) || isempty(regexp(node, ':.+$', 'once'))
    return;
end
key = keyOf(node);
for j = 1:numel(nodes)
    if strcmp(keyOf(nodes{j}), key) && strcmpi(names{j}, name)
        k = j;
        return;
    end
end
end

function k = keyOf(node)
node = strtrim(char(node));
try
    k = char(did2.schema.curieKey(node));
catch
    k = lower(node);
end
end
