function tests = testRawV1RoundTripBath
%TESTRAWV1ROUNDTRIPBATH stimulus_bath read as raw v1, and its round trip.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes), [early migration pieces
%   fixed] (1) (one migrator per class: the old +migrators/stimulus_bath.m,
%   never reached, is deleted) and [migration reliability practices] (a) (a
%   round trip per class, did2.convert.roundtrip.check).
%
%   THE v1 DOCUMENTS ARE THE WRITER'S. +setup/+NDIMaker/stimulusDocMaker.m
%   createBathDocs (Dabrowska) and +setup/+conv/+marder/marderbath.m (Marder),
%   NDI-matlab locked `main` 3cb19a8: ndi.document('stimulus_bath',
%   'stimulus_bath', {location {ontologyNode, name}, mixture_table}, 'epochid',
%   epochid) + session.newdocument(), then stimulus_element_id. The
%   mixture_table is ndi.database.fun.writetablechar's text (a header row,
%   names with a comma double-quoted); the tables below are corpus Dab's own
%   (its 1,605 baths hold four shapes: one drug, two drugs, the ACSF, the ACSF
%   with a drug). The location's name is ndi.ontology.lookup's for the node
%   ('Baths, Water, Laboratory' for NCIm:C0179246, as corpus Dab holds it). The
%   templates are copied verbatim to tests/+did2/fixtures/ndi_templates
%   (stimulus_bath, epochid, base, element, subject). The stimulator is an
%   ndi.probe.timeseries.stimulator element of type `stimulator`, as corpus Dab
%   holds it.
%
%   WHAT HAPPENS TO THEM. Pass 1 defers every whole bath
%   (did2:convert:needsSessionContext, as before the switch); the coarse DID
%   pass did2.convert.resolveDeferredBaths assembles it from the quarantined
%   source: the manipulation (the v1 id; value kind formulation; entity the
%   stimulator's subject), its session anchor, the formulation and one chemical
%   per row, and for an anatomical location that location's region part (a
%   tissue entity, its anatomical-structure assertion and its part_of
%   relation, did2.convert.regionPart), which the bath is about. The round trip
%   is of THAT output. Since [one bath shape] (Jess Haley, 2026-10-27) the
%   stimulator is the manipulation's instrument_id (depends_on(1).value comes
%   back), and the epoch is handed on to did2.convert.epochMint, which re-points
%   the anchor at the epoch entity (testTheEpochAnchoredBathRoundTrips: nothing
%   lost). KNOWN FINDINGS of the bath pass's own output, listed exactly:
%     epochid.epochid         the anchor is still on the session until epochMint
%                             re-points it
%   A table with a pH row is no longer a finding: it goes on the formulation's
%   `ph`, which keeps no ontology node (NCIm:C4048290) and not where the row
%   stood, and the round trip counts it equal (Decided by Jess Haley,
%   2026-10-27 [bath ph and osmolarity are formulation fields]). Dabrowska's
%   ACSF, whose carbogen row is in "saturation" and osm row in "osm", is
%   carried whole as v1 (carry-155; Decided by Jess Haley, 2026-11-03 [Dab
%   bath units are Dabrowska's]).
%   Nothing is invented or unplaced.
%   THE TERM CHECK ([bath terms checked, unregistered baths carried], Decided
%   by Jess Haley, 2026-11-30): the pass runs with TermRegistry as its caller
%   set it (armed by default), and the writer's tables name terms the registry
%   does not hold, so with the check on those baths are carried whole as v1
%   (testWriterBathsRoundTrip); a bath of registered terms converts
%   (testARegisteredBathConvertsWithTheCheckOn). The tests of how a bath is
%   assembled run with the check off (assembleWithTheCheckOff).
%   THE CORRECTION TABLES ([bath chemicals take ChEBI], [bath units corrected,
%   not synonyms], [bath with an unregistered term carry row], Decided by Jess
%   Haley, 2026-11-30): a v1 NCIm chemical with a registered ChEBI row is
%   written under the ChEBI node, OM:MolarVolumeUnit "Molar" and OM:Acidity
%   "pH" as om:molar and UO:0000196 (did2.convert.bathTermCorrections), and
%   the round trip reverses both; a bath with a chemical the table does not
%   map, and the registry does not hold, is carried citing carry-180.
%   THE NCIM-ONLY CHEMICALS (the same decision): Dab's NCIm:C0069860,
%   NCIm:C1172904 and NCIm:C0078080 have no ChEBI node and keep their NCIm
%   node. did-schema registers them under names that are not Dab's v1 names,
%   and each ChEBI row's NCIm node as its `equivalent`; with those rows the
%   three are written under their node and registered name and the round trip
%   gives v1's name back. THE TESTS REQUIRE THOSE ROWS ([bath tests require
%   the NCIm rows], Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the rows are on did-schema
%   main since #406, aabe9311): requireNcimRows fails unless the registry
%   holds all three NCIm-only chemicals and the NCIm `equivalent` on every
%   ChEBI row (11 of 11, carbogen's NCIm:CL1445492 included), so a change
%   that drops them fails. The "without the rows" branches #555 carried
%   (the three carried under carry-180) are removed, not inverted: the
%   decision makes that registry invalid.
%   A CHEMICAL WITH AN EMPTY OR PREFIX-ONLY NODE (Decided by Jess Haley,
%   2026-12-22 [the Dab vasotocin antagonist is a staged EMPTY term],
%   VH-Lab/DID-matlab#730): it is written as the one registered term whose
%   name is v1's name exactly (did2.convert.termByExactName), and the round
%   trip compares it under that term's node; with no such term, or two, its
%   bath is carried (carry-180). NDI's Dabrowska table misspells it (no
%   opening bracket); that spelling is corrected to EMPTY:0000597 by the
%   NAME CORRECTIONS table (Decided by Jess Haley, 2026-12-22 [a v1
%   misspelling of a registered term is corrected in migration]), not by a
%   registry synonym. The tests of the registered vasotocin antagonist
%   require its row, EMPTY:0000597 (requireVasotocinRow).
tests = functiontests(localfunctions);
end

% ===================== the writer's documents round trip ==================

function testWriterBathsRoundTrip(testCase)
% THE CHECK IS ON ([bath terms checked, unregistered baths carried], Decided
% by Jess Haley, 2026-11-30, did-schema
% docs/plans/did_v2_go_forward_class_audit.md): "`resolveDeferredBaths` runs
% with the term check on: a bath whose chemical or location term (taken from
% the v1 dataset's own mixture table ...) is not registered stays carried as
% v1, lossless". INVERTED: the writer's Dab and Marder baths converted while
% the pass turned the check off; their chemicals (NCIm:C1098706, ...), their
% unit OM:MolarVolumeUnit and the Marder location UBERON:8910010 are not in
% the registry, so each is now carried whole as v1, nothing lost, counted in
% baths_carried_unregistered_term, its note naming the refused term. The two
% carried before assembly (carry-155; a field no resolver reads) are carried
% as before. CONTROL: a bath whose every term is registered (CHEBI:26710
% "sodium chloride" in om:molar, at the generic bath) still converts with the
% check on (testARegisteredBathConvertsWithTheCheckOn).
% INVERTED AGAIN 2026-11-30 for two cases ([bath chemicals take ChEBI], [bath
% units corrected, not synonyms], Decided by Jess Haley, 2026-11-30): Dab's
% one drug (NCIm:C1098706 in OM:MolarVolumeUnit "Molar") and the ACSF in read
% units (each chemical NCIm with a ChEBI row, or CHEBI:86158; its pH row in
% OM:Acidity) are written under their ChEBI nodes, om:molar and UO:0000196,
% all registered, so they convert with the check on; the known finding is the
% one testARegisteredBathConvertsWithTheCheckOn has (the anchor is on the
% session until epochMint re-points it). Dab's two drugs (NCIm:C0078080 has no
% ChEBI node) and Marder's bath (its location UBERON:8910010) are still
% carried, now citing carry-180 ([bath with an unregistered term carry row]).
% INVERTED 2026-11-30 for Dab's two drugs, with did-schema's NCIm-only rows
% (requireNcimRows, [bath tests require the NCIm rows]): NCIm:C0078080 is
% registered under its NCIm node, so the bath converts, and the round trip
% gives back v1's name for it (did-schema #400's quick tests, run
% 46359690064, lost stimulus_bath.mixture_table here before the round trip
% did). CONTROL: Marder's bath is still carried (its location).
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
requireNcimRows(testCase);
% {label, the bath, outcome: 'converts', 'unregistered' (carried, carry-180)
% or 'carried' (before assembly)}
cases = { ...
    'Dab one drug (mapped to ChEBI)', dabBath(oneDrug()), 'converts'; ...
    'Dab two drugs (a name with commas; one NCIm-only)', dabBath(twoDrugs()), 'converts'; ...
    'Dab ACSF (pH, carbogen, osm): carried, carry-155', dabBath(acsf()), 'carried'; ...
    'Dab ACSF with a drug: carried, carry-155', dabBath(acsfWithDrug()), 'carried'; ...
    'an ACSF in read units (pH; mapped to ChEBI)', dabBath(acsfReadUnits()), 'converts'; ...
    'Marder anatomical location (UBERON:8910010)', marderBath(), 'unregistered'; ...
    'a location field no resolver reads', withLocationExtra(), 'carried'};
for k = 1:size(cases, 1)
    [label, v1, outcome] = cases{k, :};
    [mine, out] = bathOutputs(v1);
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
    verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
    verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
    if isfield(out, 'deferred_bath_resolution')
        verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unregistered_term, ...
            double(strcmp(outcome, 'unregistered')), [label ': counted']);
    end
    switch outcome
        case 'converts'
            verifyFalse(testCase, r.carried, [label ': carried']);
            verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 1, label);
            verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, ...
                sprintf('%s: lost %s', label, describeLost(r)));
            verifyTrue(testCase, any(strcmp('stimulus_bath.mixture_table', [r.matched, r.equivalent])), ...
                [label ': the mixture table']);
        otherwise
            verifyTrue(testCase, r.carried, [label ': carried?']);
            verifyEmpty(testCase, lostPaths(r), sprintf('%s: lost %s', label, describeLost(r)));
    end
    if strcmp(outcome, 'unregistered')
        verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 0, label);
        n = out.summary.migration_notes.carried_as_v1;
        ix = find(strcmp(n.ids, v1.base.id), 1);
        assertNotEmpty(testCase, ix, [label ': no carried_as_v1 note']);
        verifyTrue(testCase, contains(n.details{ix}, 'term registry does not hold'), ...
            sprintf('%s: the note does not give the reason: %s', label, n.details{ix}));
        verifyTrue(testCase, startsWith(n.details{ix}, '[carry-180] needs_mapping:'), ...
            sprintf('%s: the note does not cite carry-180: %s', label, n.details{ix}));
        verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-180')), [label ': no carry-180 row']);
    end
end
end

function testARegisteredBathConvertsWithTheCheckOn(testCase)
% CONTROL for testWriterBathsRoundTrip ([bath terms checked, unregistered
% baths carried], Jess Haley, 2026-11-30): with the check on, a bath whose
% chemical (CHEBI:26710 "sodium chloride") and unit (om:molar "molar") are
% registered, at the generic bath (no location term written), converts: the
% manipulation, its formulation and its chemical, nothing carried, the same
% finding as before (the anchor is on the session until epochMint re-points
% it), and the check is still on after the pass.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
v1 = dabBath(registeredSaline());
[mine, out] = bathOutputs(v1);
verifyTrue(testCase, did2.schema.cache.strictMode('TermRegistry'), 'the pass left the check on');
verifyEmpty(testCase, quarantinedBaths(out), 'left quarantined');
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.baths_resolved, 1);
verifyEqual(testCase, rep.baths_carried_unregistered_term, 0);
verifyEqual(testCase, rep.refused_bath_assembly_failed, 0);
classes = cellfun(@(d) char(did2.unittest.helpers.classKey(d)), mine, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(classes, 'manipulation+formulation')), strjoin(classes, ', '));
verifyTrue(testCase, any(strcmp(classes, 'formulation')), strjoin(classes, ', '));
verifyTrue(testCase, any(strcmp(classes, 'chemical')), strjoin(classes, ', '));
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
end

% ============ the bath correction tables (2026-11-30) =====================
% Decided by Jess Haley, 2026-11-30 (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): [bath chemicals take ChEBI],
% [bath units corrected, not synonyms], [bath with an unregistered term carry
% row], [carbogen is one chemical], [vasotocin antagonist waits for the Dab
% import]. The tables are did2.convert.bathTermCorrections.

function testEveryTableChemicalIsARegisteredChEBITerm(testCase)
% the 23 rows: v1's NCIm node -> the ChEBI node, written under the registry's
% name, and reversed to v1's node and v1's own name; each ChEBI node is
% registered (the first 11 on did-schema main ca0e296b; the other 12, the rest
% of NDI's Dabrowska, Marder and Birren mixture-table chemicals with a ChEBI
% node, by did-schema #536). Carbogen is one chemical, CHEBI:757169
% ([carbogen is one chemical]).
expected = { ...
    'NCIm:C0032825',  'potassium chloride',                     'CHEBI:32588'; ...
    'NCIm:C0074722',  'sodium bicarbonate',                     'CHEBI:32139'; ...
    'NCIm:C1165377',  'sodium phosphate, monobasic, anhydrous', 'CHEBI:37585'; ...
    'NCIm:C0017725',  'D-glucose',                              'CHEBI:17634'; ...
    'NCIm:C0724622',  'magnesium chloride hexahydrate',         'CHEBI:86345'; ...
    'NCIm:C1098706',  'arginine-vasopressin',                   'CHEBI:34543'; ...
    'NCIm:C0030095',  'oxytocin',                               'CHEBI:7872'; ...
    'NCIm:C0218068',  'relcovaptan',                            'CHEBI:93701'; ...
    'NCIm:C1136571',  'nelivaptan',                             'CHEBI:749076'; ...
    'NCIm:CL1445492', 'carbogen',                               'CHEBI:757169'; ...
    'NCIm:C0037494',  'sodium chloride',                        'CHEBI:26710'; ...
    'NCIm:C0003968',  'ascorbic acid',                          'CHEBI:29073'; ...
    'NCIm:C0031890',  'picrotoxin',                             'CHEBI:134126'; ...
    'NCIm:C0045858',  '2-Amino-5-phosphopentanoic acid',        'CHEBI:138644'; ...
    'NCIm:C0099122',  '6-Cyano-7-nitroquinoxaline-2,3-dione',   'CHEBI:34468'; ...
    'NCIm:C0212364',  'clozapine N-oxide',                      'CHEBI:169893'; ...
    'NCIm:C0006686',  'calcium chloride',                       'CHEBI:3312'; ...
    'NCIm:C1572489',  'magnesium sulfate anhydrous',            'CHEBI:32599'; ...
    'NCIm:C0024472',  'magnesium chloride',                     'CHEBI:6636'; ...
    'NCIm:C0039705',  'tetrodotoxin',                           'CHEBI:9506'; ...
    'NCIm:C0041175',  'Tromethamine',                           'CHEBI:9754'; ...
    'NCIm:C0145330',  'Chloride, Tetraethylammonium',           'CHEBI:78161'; ...
    'NCIm:C0220874',  'maleic acid',                            'CHEBI:18300'};
t = did2.convert.bathTermCorrections('tables');
verifyEqual(testCase, numel(t.chemicals), size(expected, 1), 'the table has 23 rows');
verifyEqual(testCase, sort({t.chemicals.v1_node}), sort(expected(:, 1)'), 'the table''s v1 nodes');
ix = did2.schema.termIndex();
assertTrue(testCase, ix.present, 'no term registry: nothing could be checked');
for k = 1:size(expected, 1)
    [v1node, v1name, chebi] = expected{k, :};
    w = did2.convert.bathTermCorrections('chemical', v1node, v1name);
    verifyEqual(testCase, w.node, chebi, [v1node ': the ChEBI node']);
    reg = did2.convert.registeredTerm(chebi, '');
    verifyNotEmpty(testCase, reg.name, [chebi ': not registered']);
    verifyEqual(testCase, w.name, reg.name, [v1node ': the registered name']);
    verifyTrue(testCase, did2.schema.termRegistered(w, ix), [chebi ': refused by the term check']);
    back = did2.convert.bathTermCorrections('v1chemical', w.node, w.name);
    verifyEqual(testCase, back.node, v1node, [chebi ': v1''s node']);
    verifyEqual(testCase, back.name, v1name, [chebi ': v1''s own name']);
end
% the ChEBI rows' `equivalent` ([bath tests require the NCIm rows]): every
% ChEBI row, carbogen's included (did-schema #406 gave CHEBI:757169 the
% equivalent NCIm:CL1445492), states exactly its v1 NCIm node; the table
% still writes the ChEBI node
requireNcimRows(testCase);
for k = 1:size(expected, 1)
    [v1node, ~, chebi] = expected{k, :};
    e = ix.byNode(did2.schema.curieKey(chebi));
    verifyEqual(testCase, e.equivalent, {v1node}, [chebi ': the equivalent is not v1''s node']);
end
% INVERTED 2026-11-30 (was: the three NCIm-only chemicals are written as
% given and are not registered). With did-schema's NCIm-only rows, each is
% written under its NCIm node and the registered name, which is not Dab's v1
% name, passes the term check, and reverses to v1's node and v1's own name.
ncimOnly = { ...
    'NCIm:C0069860', '[Thr4, Gly7]-oxytocin',                     'oxytocin, Thr(4)-Gly(7)-'; ...
    'NCIm:C1172904', 'argipressin, dCha(4)',                      'argipressin, dCha(4)-'; ...
    'NCIm:C0078080', 'd(CH2)5(1),Tyr(Me)(2),Arg(8)]-vasopressin', ...
    'vasopressin, 1-(1-mercaptocyclohexaneacetic acid)-2-(O-methyl-L-tyrosine)-8-L-arginine-'};
t = did2.convert.bathTermCorrections('tables');
% Marder's crustacean cardioactive peptide (did-schema #536) is the fourth row;
% its registered name is Marder's v1 name, so it is checked below, not here
verifyEqual(testCase, {t.ncim_only.node}, [ncimOnly(:, 1)', {'NCIm:C0286028'}], 'the NCIm-only table');
verifyEqual(testCase, {t.ncim_only.v1_name}, [ncimOnly(:, 2)', {'crustacean cardioactive peptide'}], ...
    'the NCIm-only table''s v1 names');
for k = 1:size(ncimOnly, 1)
    [node, v1name, regname] = ncimOnly{k, :};
    w = did2.convert.bathTermCorrections('chemical', node, v1name);
    verifyEqual(testCase, w.node, node, [v1name ': the node changed']);
    verifyTrue(testCase, did2.schema.termRegistered(w, ix), [v1name ': not registered']);
    verifyEqual(testCase, w.name, regname, [v1name ': not the registered name']);
    verifyNotEqual(testCase, w.name, v1name, [v1name ': the fixture''s names are the same']);
    back = did2.convert.bathTermCorrections('v1chemical', w.node, w.name);
    verifyEqual(testCase, back.node, node, [v1name ': v1''s node']);
    verifyEqual(testCase, back.name, v1name, [v1name ': v1''s own name']);
    key = did2.convert.bathTermCorrections('chemicalKey', node);
    verifyTrue(testCase, key.mapped, [v1name ': not compared by its node']);
end
% Marder's crustacean cardioactive peptide ([bath chemicals take ChEBI]: "a
% chemical with no ChEBI node (... Marder's crustacean cardioactive peptide)
% keeps its NCIm node"): written under its NCIm node and registered name
% (which is Marder's v1 name), passes the term check, reverses to itself
ccap = {'NCIm:C0286028', 'crustacean cardioactive peptide'};
w = did2.convert.bathTermCorrections('chemical', ccap{:});
verifyEqual(testCase, w.node, ccap{1}, 'crustacean cardioactive peptide: the node changed');
verifyEqual(testCase, w.name, ccap{2}, 'crustacean cardioactive peptide: not the registered name');
verifyTrue(testCase, did2.schema.termRegistered(w, ix), 'crustacean cardioactive peptide: not registered');
back = did2.convert.bathTermCorrections('v1chemical', w.node, w.name);
verifyEqual(testCase, {back.node, back.name}, ccap, 'crustacean cardioactive peptide: v1''s term');
key = did2.convert.bathTermCorrections('chemicalKey', ccap{1});
verifyTrue(testCase, key.mapped, 'crustacean cardioactive peptide: not compared by its node');
% INVERTED 2026-12-22 (was: the empty node of the vasotocin antagonist names
% no row in either table, is written as given, and is not registered). [a v1
% misspelling of a registered term is corrected in migration]: Dab's spelling
% is the one NAME CORRECTIONS row, written as EMPTY:0000597
% (testAnEmptyNodeChemicalResolvesByItsExactName checks it against the
% registry), compared by that node; the empty node alone names no row.
c = {'NCIm:', 'd(CH2)5(1), D-Tyr(2), Thr(4), Orn(8), des-Gly-NH2(9)]-Vasotocin trifluoroacetate salt'};
verifyEqual(testCase, numel(t.name_corrections), 1, 'the name corrections table has one row');
verifyEqual(testCase, {t.name_corrections.v1_node, t.name_corrections.v1_name, ...
    t.name_corrections.node}, [c, {'EMPTY:0000597'}], 'the name corrections row');
key = did2.convert.bathTermCorrections('chemicalKey', c{:});
verifyTrue(testCase, key.mapped, [c{2} ': not compared by its node']);
verifyEqual(testCase, key.node, did2.schema.curieKey('EMPTY:0000597'), [c{2} ': not EMPTY:0000597']);
key = did2.convert.bathTermCorrections('chemicalKey', c{1});
verifyFalse(testCase, key.mapped, 'the empty node alone: in a table');
end

function testAMappedChemicalBecomesChEBIAndRoundTrips(testCase)
% [bath chemicals take ChEBI]: with the check on, a bath of the ten mapped
% chemicals Dab states in molar converts; every chemical document names the
% ChEBI node under its registered name (no NCIm node is written), and the
% round trip rebuilds v1's NCIm node and v1's own name row by row
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
v1 = dabBath(mappedChemicals());
[mine, out] = bathOutputs(v1);
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.baths_resolved, 1, 'not converted');
verifyEqual(testCase, rep.baths_carried_unregistered_term, 0);
subs = substancesOf(mine);
src = tableRows(v1.stimulus_bath.mixture_table);
assertEqual(testCase, numel(subs), numel(src), 'one chemical per row');
for k = 1:numel(src)
    w = did2.convert.bathTermCorrections('chemical', src(k).node, src(k).name);
    verifyTrue(testCase, startsWith(w.node, 'CHEBI:'), [src(k).node ': not mapped']);
    verifyEqual(testCase, subs{k}.node, w.node, [src(k).name ': the ChEBI node']);
    verifyEqual(testCase, subs{k}.name, did2.convert.registeredTerm(w.node, '').name, ...
        [src(k).name ': the registered name']);
end
verifyEmpty(testCase, regexp(strjoin(cellfun(@(d) jsonencode(d.toStruct()), mine, ...
    'UniformOutput', false), ' '), 'NCIm:C', 'once'), 'an NCIm node was written');
back = did2.convert.roundtrip.stimulus_bath(structs(mine));
rows = tableRows(back.stimulus_bath.mixture_table);
assertEqual(testCase, numel(rows), numel(src), 'rows rebuilt');
for k = 1:numel(src)
    verifyEqual(testCase, rows(k).node, src(k).node, sprintf('row %d: v1''s node', k));
    verifyEqual(testCase, rows(k).name, src(k).name, sprintf('row %d: v1''s own name', k));
    verifyEqual(testCase, rows(k).unode, 'OM:MolarVolumeUnit', sprintf('row %d: v1''s unit', k));
    verifyEqual(testCase, rows(k).uname, 'Molar', sprintf('row %d: v1''s unit name', k));
end
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
% CONTROL: the comparison still sees a different chemical -- v1 naming
% potassium chloride where the output came from sodium chloride is lost
other = v1;
other.stimulus_bath.mixture_table = strrep(v1.stimulus_bath.mixture_table, ...
    'NCIm:C0037494,"sodium chloride"', 'NCIm:C0032825,"potassium chloride"');
verifyNotEqual(testCase, other.stimulus_bath.mixture_table, v1.stimulus_bath.mixture_table, ...
    'the fixture changed the row');
r = did2.convert.roundtrip.check(other, mine);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), describeLost(r));
% CONTROL: and a different name for a chemical the table does not map
v2 = dabBath(alreadyChEBI());
mine2 = bathOutputs(v2);
renamed = v2;
renamed.stimulus_bath.mixture_table = strrep(v2.stimulus_bath.mixture_table, ...
    ',FE201874,', ',FE 201874,');
verifyNotEqual(testCase, renamed.stimulus_bath.mixture_table, v2.stimulus_bath.mixture_table, ...
    'the fixture renamed the row');
r = did2.convert.roundtrip.check(renamed, mine2);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), describeLost(r));
end

function testTheOtherTablesChemicalsBecomeChEBIAndRoundTrip(testCase)
% [bath chemicals take ChEBI] for the rest of NDI's v1 mixture tables
% (did-schema #536): with the check on, a bath of the 12 chemicals added to
% the table (Dab's ascorbic acid, picrotoxin, AP5, CNQX and clozapine N-oxide;
% Marder's calcium chloride, magnesium sulfate, magnesium chloride,
% tetrodotoxin, Tromethamine, tetraethylammonium chloride and maleic acid,
% each as NDI's table writes it, in molar) converts; every chemical names its
% ChEBI node under the registered name, no NCIm node is written, and the round
% trip rebuilds v1's NCIm node and v1's own name row by row. A bath of
% Marder's crustacean cardioactive peptide (no ChEBI node) converts under its
% registered NCIm node and round-trips.
% CONTROL: before this table change each of these chemicals was refused by the
% term check and its bath carried (carry-180): the same bath with one row's
% node replaced by an unregistered one is still carried.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
requireNcimRows(testCase);
v1 = dabBath(otherTablesChemicals());
[mine, out] = bathOutputs(v1);
rep = out.deferred_bath_resolution;
verifyEmpty(testCase, quarantinedBaths(out), 'left quarantined');
verifyEqual(testCase, rep.baths_resolved, 1, 'not converted');
verifyEqual(testCase, rep.baths_carried_unregistered_term, 0, 'carried');
subs = substancesOf(mine);
src = tableRows(v1.stimulus_bath.mixture_table);
assertEqual(testCase, numel(src), 12, 'the fixture has 12 rows');
assertEqual(testCase, numel(subs), numel(src), 'one chemical per row');
for k = 1:numel(src)
    w = did2.convert.bathTermCorrections('chemical', src(k).node, src(k).name);
    verifyTrue(testCase, startsWith(w.node, 'CHEBI:'), [src(k).node ': not mapped']);
    verifyEqual(testCase, subs{k}.node, w.node, [src(k).name ': the ChEBI node']);
    verifyEqual(testCase, subs{k}.name, did2.convert.registeredTerm(w.node, '').name, ...
        [src(k).name ': the registered name']);
end
verifyEmpty(testCase, regexp(strjoin(cellfun(@(d) jsonencode(d.toStruct()), mine, ...
    'UniformOutput', false), ' '), 'NCIm:C', 'once'), 'an NCIm node was written');
back = did2.convert.roundtrip.stimulus_bath(structs(mine));
rows = tableRows(back.stimulus_bath.mixture_table);
assertEqual(testCase, numel(rows), numel(src), 'rows rebuilt');
for k = 1:numel(src)
    verifyEqual(testCase, rows(k).node, src(k).node, sprintf('row %d: v1''s node', k));
    verifyEqual(testCase, rows(k).name, src(k).name, sprintf('row %d: v1''s own name', k));
end
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
% the NCIm-only chemical
v1 = dabBath(['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C0286028,"crustacean cardioactive peptide",1e-06,OM:MolarVolumeUnit,Molar' newline]);
[mine, out] = bathOutputs(v1);
verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 1, 'CCAP: not converted');
subs = substancesOf(mine);
assertEqual(testCase, numel(subs), 1, 'CCAP: one chemical');
verifyEqual(testCase, subs{1}.node, 'NCIm:C0286028', 'CCAP: the NCIm node');
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried, 'CCAP');
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
% CONTROL: an unregistered node in the same bath is still refused and carried
other = dabBath(strrep(otherTablesChemicals(), 'NCIm:C0220874,"maleic acid"', ...
    'CHEBI:28001,"vancomycin"'));
verifyNotEqual(testCase, other.stimulus_bath.mixture_table, otherTablesChemicals(), ...
    'the fixture changed the row');
[~, out] = bathOutputs(other);
verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 0, 'control: converted');
verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unregistered_term, 1, ...
    'control: not carried for the unregistered term');
end

function t = otherTablesChemicals()
% the 12 chemicals added to the table by did-schema #536, v1's nodes and names
% as NDI's tables write them (dabrowska_mixtures.json, marder_mixtures.json,
% birren_mixtures.txt at NDI-matlab's locked main)
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C0003968,"ascorbic acid",0.001,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0031890,"picrotoxin",2.5e-05,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0045858,"2-Amino-5-phosphopentanoic acid",5e-05,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0099122,"6-Cyano-7-nitroquinoxaline-2,3-dione",1e-05,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0212364,"clozapine N-oxide",2e-05,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0006686,"calcium chloride",0.013,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1572489,"magnesium sulfate anhydrous",0.01,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0024472,"magnesium chloride",0.013,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0039705,"tetrodotoxin",1e-07,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0041175,"Tromethamine",0.011,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0145330,"Chloride, Tetraethylammonium",0.02,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0220874,"maleic acid",0.005,OM:MolarVolumeUnit,Molar' newline];
end

function testAnUnmappedChemicalCarriesCitingCarry180(testCase)
% [bath with an unregistered term carry row], [vasotocin antagonist waits for
% the Dab import]: a chemical the registry does not hold (the vasotocin
% antagonist's empty node) is not registered, so with the check on the bath
% is carried whole as v1, nothing lost, counted, its note citing carry-180.
% INVERTED 2026-12-22 (was: the vasotocin antagonist as NDI's Dabrowska table
% spells it, which now converts: [a v1 misspelling of a registered term is
% corrected in migration], testARegisteredEmptyNodeChemicalConvertsAndRoundTrips).
% The case is now an empty-node chemical in the same shape that no
% registered term and no correction row names, so it still carries.
% Dab's three NCIm-only chemicals are registered ([bath tests require the
% NCIm rows]) and convert (testAnNCImOnlyChemicalKeepsItsNodeAndRoundTrips).
% CONTROL: a mapped chemical in the same shape (oneDrug) converts.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
header = ['ontologyName,name,value,ontologyUnit,unitName' newline];
cases = {{'an unregistered chemical (empty node)', 'NCIm:,"d(CH2)5(1), D-Tyr(2), Thr(4), Orn(8)]-Vasotocin test analogue",4e-07,OM:MolarVolumeUnit,Molar'}};
[t, n] = did2.convert.termByExactName('d(CH2)5(1), D-Tyr(2), Thr(4), Orn(8)]-Vasotocin test analogue');
verifyEqual(testCase, n, 0, 'the fixture''s chemical is a registered name');
verifyEmpty(testCase, t, 'the fixture''s chemical resolves');
for c = cases
    label = c{1}{1};
    row = c{1}{2};
    v1 = dabBath([header row newline]);
    [mine, out] = bathOutputs(v1);
    rep = out.deferred_bath_resolution;
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    verifyEqual(testCase, rep.baths_carried_unregistered_term, 1, [label ': counted']);
    verifyEqual(testCase, rep.baths_resolved, 0, label);
    verifyEqual(testCase, rep.refused_bath_assembly_failed, 0, label);
    assertEqual(testCase, numel(mine), 1, [label ': not one document, the carry']);
    verifyEqual(testCase, char(mine{1}.get('document_class.schema_version')), 'did_v1', label);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyTrue(testCase, r.carried, label);
    verifyEmpty(testCase, lostPaths(r), sprintf('%s: lost %s', label, describeLost(r)));
    n = out.summary.migration_notes.carried_as_v1;
    ix = find(strcmp(n.ids, v1.base.id), 1);
    assertNotEmpty(testCase, ix, [label ': no carried_as_v1 note']);
    verifyTrue(testCase, startsWith(n.details{ix}, '[carry-180] needs_mapping:'), ...
        sprintf('%s: the note does not cite carry-180: %s', label, n.details{ix}));
    verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-180')), [label ': no carry-180 row']);
end
v1 = dabBath(oneDrug());
[~, out] = bathOutputs(v1);
verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 1, 'control: a mapped chemical converts');
verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unregistered_term, 0, 'control');
end

function testAnNCImOnlyChemicalKeepsItsNodeAndRoundTrips(testCase)
% [bath chemicals take ChEBI] (Decided by Jess Haley, 2026-11-30): "a chemical
% with no ChEBI node ... keeps its NCIm node". With did-schema's NCIm-only rows
% (requireNcimRows, [bath tests require the NCIm rows]), a bath of each of
% Dab's three converts with the check on: its chemical names the NCIm node
% under the registered name, which is not Dab's v1 name, and the round trip
% rebuilds v1's node and v1's own name, nothing lost but the known
% epochid.epochid.
% CONTROL: v1 naming another NCIm-only chemical's node is reported lost, so
% the comparison by node still sees a different chemical.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
requireNcimRows(testCase);
header = ['ontologyName,name,value,ontologyUnit,unitName' newline];
cases = ncimOnlyRows();
for k = 1:numel(cases)
    label = cases{k}{1};
    row = cases{k}{2};
    v1 = dabBath([header row newline]);
    [mine, out] = bathOutputs(v1);
    rep = out.deferred_bath_resolution;
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    verifyEqual(testCase, rep.baths_resolved, 1, [label ': not converted']);
    verifyEqual(testCase, rep.baths_carried_unregistered_term, 0, [label ': carried']);
    src = tableRows(v1.stimulus_bath.mixture_table);
    subs = substancesOf(mine);
    assertEqual(testCase, numel(subs), 1, [label ': one chemical']);
    reg = did2.convert.registeredTerm(src(1).node, '');
    verifyEqual(testCase, subs{1}.node, src(1).node, [label ': the NCIm node']);
    verifyEqual(testCase, subs{1}.name, reg.name, [label ': the registered name']);
    verifyNotEqual(testCase, subs{1}.name, src(1).name, [label ': v1''s name was written']);
    back = did2.convert.roundtrip.stimulus_bath(structs(mine));
    rows = tableRows(back.stimulus_bath.mixture_table);
    assertEqual(testCase, numel(rows), 1, [label ': rows rebuilt']);
    verifyEqual(testCase, rows(1).node, src(1).node, [label ': v1''s node']);
    verifyEqual(testCase, rows(1).name, src(1).name, [label ': v1''s own name']);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyFalse(testCase, r.carried, label);
    verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, sprintf('%s: lost %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
    verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
    % CONTROL: another NCIm-only node in v1 is lost
    other = v1;
    other.stimulus_bath.mixture_table = strrep(v1.stimulus_bath.mixture_table, ...
        src(1).node, cases{mod(k, numel(cases)) + 1}{3});
    verifyNotEqual(testCase, other.stimulus_bath.mixture_table, v1.stimulus_bath.mixture_table, ...
        [label ': the fixture changed the node']);
    r = did2.convert.roundtrip.check(other, mine);
    verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), ...
        sprintf('%s: control: %s', label, describeLost(r)));
end
end

function testTermByExactNameNeedsOneExactName(testCase)
% [the Dab vasotocin antagonist is a staged EMPTY term] (Decided by Jess
% Haley, 2026-12-22): a name resolves to a registered term only when it is
% that term's registered name exactly and exactly one registered term has it.
% The registry here is built in the test, so each case is the only cause.
reg = struct('terms', {{ ...
    termRow('EMPTY:0000901', 'Alpha-Compound salt'), ...
    termRow('EMPTY:0000902', 'shared name'), ...
    termRow('EMPTY:0000903', 'shared name'), ...
    termRow('', 'a staged name')}});
ix = did2.schema.termIndex(reg);
assertTrue(testCase, ix.present, 'the test registry was not read');
assertEqual(testCase, double(ix.byNode.Count), 3, 'denominator: three terms with a node');
[t, n] = did2.convert.termByExactName('Alpha-Compound salt', ix);
verifyEqual(testCase, n, 1, 'one exact name: counted');
assertNotEmpty(testCase, t, 'one exact name: not resolved');
verifyEqual(testCase, {t.node, t.name}, {'EMPTY:0000901', 'Alpha-Compound salt'}, 'one exact name');
[t, n] = did2.convert.termByExactName('  Alpha-Compound salt ', ix);
verifyEqual(testCase, n, 1, 'surrounding white space is not part of the name');
verifyNotEmpty(testCase, t, 'surrounding white space');
% a name the spacing-blind lookup (termNameKey) would find is not the exact name
% (the first three are, the fixture checks); nor is a name with a bracket more
near = {'alpha-compound salt', 'Alpha Compound salt', 'AlphaCompound salt'};
for other = near
    verifyTrue(testCase, isKey(ix.byName, did2.schema.termNameKey(other{1})), ...
        [other{1} ': the fixture is not a name the spacing-blind lookup finds']);
end
for other = [near, {'[Alpha-Compound salt'}]
    [t, n] = did2.convert.termByExactName(other{1}, ix);
    verifyEqual(testCase, n, 0, [other{1} ': counted as the exact name']);
    verifyEmpty(testCase, t, [other{1} ': resolved']);
end
[t, n] = did2.convert.termByExactName('shared name', ix);
verifyEqual(testCase, n, 2, 'two terms with the name: both counted');
verifyEmpty(testCase, t, 'two terms with the name: resolved to one');
[t, n] = did2.convert.termByExactName('a staged name', ix);
verifyEqual(testCase, n, 0, 'a staged term (no node) is not counted');
verifyEmpty(testCase, t, 'a staged term: resolved');
[t, n] = did2.convert.termByExactName('', ix);
verifyEqual(testCase, n, 0, 'no name');
verifyEmpty(testCase, t, 'no name');
[t, n] = did2.convert.termByExactName('Alpha-Compound salt', did2.schema.termIndex(struct('title', 'no registry')));
verifyEqual(testCase, n, 0, 'no registry: nothing resolves');
verifyEmpty(testCase, t, 'no registry');
end

function r = termRow(node, name)
r = struct('name', name, 'node', node, 'definition', 'a test term', 'status', 'decided', ...
    'obsolete', false, 'number_unit', false, 'canonical_unit', false, 'factor', false, ...
    'equivalent', {{}}, 'synonyms', {{}});
end

function testAnEmptyNodeChemicalResolvesByItsExactName(testCase)
% [the Dab vasotocin antagonist is a staged EMPTY term] (Decided by Jess
% Haley, 2026-12-22): "Once registered, those baths migrate." A mixture-table
% chemical written with an empty node or a prefix-only node (`NCIm:`, as Dab
% writes the vasotocin antagonist) is written as the registered term whose
% name is its name exactly, and compares under that term's node. EMPTY:0000597
% is also the NAME CORRECTIONS node ([a v1 misspelling of a registered term is
% corrected in migration], Jess Haley, 2026-12-22), so it compares by its node
% alone (K.mapped true): v1's misspelling and the registered name are one
% chemical. A term found by its exact name that no correction row names still
% has its name compared (K.mapped false): checked on a registered term outside
% every table (EMPTY:0000409, the bath solution variable). CORRECTED
% 2026-12-22: this test first said the vasotocin antagonist's name is
% compared, which the correction row (added after it) makes false.
ix = did2.schema.termIndex();
requireVasotocinRow(testCase, ix);
name = vasotocinName();
for node = {'NCIm:', '', 'NCIm: '}
    w = did2.convert.bathTermCorrections('chemical', node{1}, name);
    verifyEqual(testCase, {w.node, w.name}, {'EMPTY:0000597', name}, ...
        sprintf('node "%s": not the registered term', node{1}));
    verifyTrue(testCase, did2.schema.termRegistered(w, ix), sprintf('node "%s": not registered', node{1}));
    key = did2.convert.bathTermCorrections('chemicalKey', node{1}, name);
    written = did2.convert.bathTermCorrections('chemicalKey', w.node, w.name);
    verifyEqual(testCase, key.node, written.node, sprintf('node "%s": v1 and v2 compare apart', node{1}));
    verifyTrue(testCase, key.mapped && written.mapped, ...
        sprintf('node "%s": the correction node is not compared by its node', node{1}));
end
% an exact-name match that no correction row names: compared under its node,
% its name still compared
plain = did2.convert.registeredTerm('EMPTY:0000409', '');
assertNotEmpty(testCase, plain.name, 'EMPTY:0000409 is not registered: nothing could be checked');
tb = did2.convert.bathTermCorrections('tables');
verifyFalse(testCase, any(strcmp({tb.name_corrections.node, tb.chemicals.node, tb.ncim_only.node}, ...
    'EMPTY:0000409')), 'the fixture''s term is in a table');
[t, n] = did2.convert.termByExactName(plain.name, ix);
assertEqual(testCase, n, 1, 'the fixture''s name is not one registered term''s');
verifyEqual(testCase, t.node, plain.node, 'the fixture''s name resolves elsewhere');
for node = {'NCIm:', ''}
    w = did2.convert.bathTermCorrections('chemical', node{1}, plain.name);
    verifyEqual(testCase, {w.node, w.name}, {plain.node, plain.name}, ...
        sprintf('exact name, node "%s": not the registered term', node{1}));
    key = did2.convert.bathTermCorrections('chemicalKey', node{1}, plain.name);
    written = did2.convert.bathTermCorrections('chemicalKey', w.node, w.name);
    verifyEqual(testCase, key.node, written.node, sprintf('exact name, node "%s": compare apart', node{1}));
    verifyFalse(testCase, key.mapped || written.mapped, ...
        sprintf('exact name, node "%s": its name is not compared', node{1}));
end
% The Dabrowska table's spelling (no opening bracket) is not the registered
% name, so the exact-name lookup alone finds nothing; the NAME CORRECTIONS
% row ([a v1 misspelling of a registered term is corrected in migration],
% Jess Haley, 2026-12-22) writes it as EMPTY:0000597 under the registered
% name, compared with it by node. INVERTED 2026-12-22 (was: written as given
% and not registered).
v1name = name(2:end);
verifyEqual(testCase, v1name(1:6), 'd(CH2)', 'the fixture''s v1 spelling');
[t, n] = did2.convert.termByExactName(v1name, ix);
verifyEqual(testCase, n, 0, 'the v1 spelling: found by the exact-name lookup alone');
verifyEmpty(testCase, t, 'the v1 spelling: resolved by the exact-name lookup alone');
for node = {'NCIm:', ''}
    w = did2.convert.bathTermCorrections('chemical', node{1}, v1name);
    verifyEqual(testCase, {w.node, w.name}, {'EMPTY:0000597', name}, ...
        sprintf('the v1 spelling, node "%s": not corrected', node{1}));
    verifyTrue(testCase, did2.schema.termRegistered(w, ix), ...
        sprintf('the v1 spelling, node "%s": not registered', node{1}));
    key = did2.convert.bathTermCorrections('chemicalKey', node{1}, v1name);
    written = did2.convert.bathTermCorrections('chemicalKey', w.node, w.name);
    verifyEqual(testCase, key.node, written.node, sprintf('the v1 spelling, node "%s": compare apart', node{1}));
    verifyTrue(testCase, key.mapped && written.mapped, ...
        sprintf('the v1 spelling, node "%s": not compared by node', node{1}));
end
back = did2.convert.bathTermCorrections('v1chemical', 'EMPTY:0000597', name);
verifyEqual(testCase, {back.node, back.name}, {'NCIm:', v1name}, 'reversed: not v1''s node and spelling');
% CONTROL: the v1 spelling with a node that has an id is not corrected
w = did2.convert.bathTermCorrections('chemical', 'NCIm:C9999999', v1name);
verifyEqual(testCase, w.node, 'NCIm:C9999999', 'the v1 spelling with an id''d node: corrected');
% CONTROL: a node with an id is read by its node, not its name
w = did2.convert.bathTermCorrections('chemical', 'NCIm:C9999999', name);
verifyEqual(testCase, w.node, 'NCIm:C9999999', 'a node with an id: replaced by the name''s term');
end

function testARegisteredEmptyNodeChemicalConvertsAndRoundTrips(testCase)
% [the Dab vasotocin antagonist is a staged EMPTY term], [a v1 misspelling of
% a registered term is corrected in migration] (Jess Haley, 2026-12-22): with
% the check on, a Dab bath naming the vasotocin antagonist with Dab's
% prefix-only node converts (it is not carried, carry-180), under its
% registered name and under NDI's Dabrowska table's spelling (no opening
% bracket, the corpus's); its chemical is EMPTY:0000597 under the registered
% name, and the round trip loses nothing but the known epochid.epochid. The
% Dabrowska spelling's round trip rebuilds v1's node and v1's spelling.
% CONTROL: v1 naming a different chemical in that row is reported lost.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
requireVasotocinRow(testCase, did2.schema.termIndex());
name = vasotocinName();
for given = {{'the registered name', name}, {'the Dabrowska spelling', name(2:end)}}
    label = given{1}{1};
    v1name = given{1}{2};
    v1 = dabBath(['ontologyName,name,value,ontologyUnit,unitName' newline ...
        'NCIm:,"' v1name '",4e-07,OM:MolarVolumeUnit,Molar' newline]);
    [mine, out] = bathOutputs(v1);
    rep = out.deferred_bath_resolution;
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    verifyEqual(testCase, rep.baths_resolved, 1, [label ': not converted']);
    verifyEqual(testCase, rep.baths_carried_unregistered_term, 0, [label ': carried (carry-180)']);
    subs = substancesOf(mine);
    assertEqual(testCase, numel(subs), 1, [label ': one chemical']);
    verifyEqual(testCase, {subs{1}.node, subs{1}.name}, {'EMPTY:0000597', name}, [label ': the registered term']);
    back = did2.convert.roundtrip.stimulus_bath(structs(mine));
    rows = tableRows(back.stimulus_bath.mixture_table);
    assertEqual(testCase, numel(rows), 1, [label ': rows rebuilt']);
    verifyEqual(testCase, {rows(1).node, rows(1).name}, {'NCIm:', name(2:end)}, ...
        [label ': not v1''s node and the Dabrowska spelling']);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyFalse(testCase, r.carried, [label ': carried']);
    verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, sprintf('%s: lost %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
    verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
    % CONTROL: another chemical in v1's row is lost
    other = v1;
    other.stimulus_bath.mixture_table = strrep(v1.stimulus_bath.mixture_table, ...
        'Vasotocin trifluoroacetate salt', 'Vasotocin acetate salt');
    verifyNotEqual(testCase, other.stimulus_bath.mixture_table, v1.stimulus_bath.mixture_table, ...
        [label ': control: the fixture did not change']);
    r = did2.convert.roundtrip.check(other, mine);
    verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), ...
        sprintf('%s: control: %s', label, describeLost(r)));
end
end

function n = vasotocinName()
% EMPTY:0000597's registered name (did-schema term registry; empty-ontology #71)
n = '[d(CH2)5(1), D-Tyr(2), Thr(4), Orn(8), des-Gly-NH2(9)]-Vasotocin trifluoroacetate salt';
end

function requireVasotocinRow(testCase, ix)
% the registry must hold EMPTY:0000597 under vasotocinName() ([the Dab
% vasotocin antagonist is a staged EMPTY term]), or these tests fail
assertTrue(testCase, ix.present, 'no term registry: nothing could be checked');
fprintf('VASOTOCIN ROW: %d registered term(s) read\n', ix.count);
key = did2.schema.curieKey('EMPTY:0000597');
assertTrue(testCase, isKey(ix.byNode, key), ['the registry does not hold EMPTY:0000597 ' ...
    '([the Dab vasotocin antagonist is a staged EMPTY term]; did-schema claude/vasotocin-term)']);
e = ix.byNode(key);
assertEqual(testCase, e.name, vasotocinName(), 'EMPTY:0000597 is registered under another name');
end

function c = ncimOnlyRows()
% Dab's three NCIm-only chemicals as NDI's Dabrowska table writes them
% (dabrowska_mixtures.json, NDI-matlab locked main): {label, row, node}
c = {{'[Thr4, Gly7]-oxytocin', 'NCIm:C0069860,"[Thr4, Gly7]-oxytocin",4e-07,OM:MolarVolumeUnit,Molar', 'NCIm:C0069860'}, ...
    {'dCha(4)-argipressin', 'NCIm:C1172904,"argipressin, dCha(4)",1e-06,OM:MolarVolumeUnit,Molar', 'NCIm:C1172904'}, ...
    {'the vasopressin analogue', 'NCIm:C0078080,"d(CH2)5(1),Tyr(Me)(2),Arg(8)]-vasopressin",1e-06,OM:MolarVolumeUnit,Molar', 'NCIm:C0078080'}};
end

function requireNcimRows(testCase)
% [bath tests require the NCIm rows] (Jess Haley, 2026-11-30, did-schema
% docs/plans/did_v2_go_forward_class_audit.md): the registry must hold
% did-schema's rows for [bath chemicals take ChEBI] -- the three NCIm-only
% chemicals, and on every ChEBI row of the table (carbogen's included) its v1
% NCIm node as `equivalent` -- or the bath tests fail. The counts are printed
% with their denominators.
ix = did2.schema.termIndex();
assertTrue(testCase, ix.present, 'no term registry: nothing could be checked');
t = did2.convert.bathTermCorrections('tables');
nodes = {t.ncim_only.node};
assertNotEmpty(testCase, nodes, 'the NCIm-only table is empty: nothing could be checked');
assertNotEmpty(testCase, t.chemicals, 'the ChEBI table is empty: nothing could be checked');
nOnly = sum(cellfun(@(n) isKey(ix.byNode, did2.schema.curieKey(n)), nodes));
nEq = 0;
for k = 1:numel(t.chemicals)
    key = did2.schema.curieKey(t.chemicals(k).node);
    if isKey(ix.byNode, key)
        e = ix.byNode(key);
        nEq = nEq + any(strcmp(e.equivalent, t.chemicals(k).v1_node));
    end
end
fprintf(['NCIM ROWS: %d of %d NCIm-only bath chemicals registered; %d of %d ' ...
    'ChEBI rows state their NCIm equivalent\n'], nOnly, numel(nodes), nEq, numel(t.chemicals));
assertTrue(testCase, nOnly == numel(nodes) && nEq == numel(t.chemicals), sprintf(['the ' ...
    'registry does not hold every NCIm row ([bath tests require the NCIm rows]): %d of %d ' ...
    'NCIm-only, %d of %d equivalents'], nOnly, numel(nodes), nEq, numel(t.chemicals)));
end

function testBathUnitsAreCorrectedAndReversed(testCase)
% [bath units corrected, not synonyms]: OM:MolarVolumeUnit "Molar" is written
% as om:molar "molar" and OM:Acidity "pH" (the pH row) as UO:0000196 "pH";
% the round trip rebuilds v1's ids. Neither v1 unit is written anywhere.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
v1 = dabBath(acsfReadUnits());
[mine, out] = bathOutputs(v1);
verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 1, 'not converted');
f = formulationOf(mine);
ing = ingredientsOf(f);
assertNotEmpty(testCase, ing);
for k = 1:numel(ing)
    verifyEqual(testCase, ing{k}.concentration.source_unit.node, 'om:molar', sprintf('ingredient %d', k));
    verifyEqual(testCase, ing{k}.concentration.source_unit.name, 'molar', sprintf('ingredient %d', k));
end
verifyEqual(testCase, did2.unittest.helpers.valueCell(f).ph.source_unit.node, 'UO:0000196');
verifyEqual(testCase, did2.unittest.helpers.valueCell(f).ph.source_unit.name, 'pH');
txt = strjoin(cellfun(@(d) jsonencode(d.toStruct()), mine, 'UniformOutput', false), ' ');
verifyEmpty(testCase, strfind(txt, 'OM:MolarVolumeUnit'), 'OM:MolarVolumeUnit was written');
verifyEmpty(testCase, strfind(txt, 'OM:Acidity'), 'OM:Acidity was written');
back = did2.convert.roundtrip.stimulus_bath(structs(mine));
rows = tableRows(back.stimulus_bath.mixture_table);
isPh = strcmp({rows.name}, 'pH');
assertEqual(testCase, nnz(isPh), 1, 'the pH row');
verifyEqual(testCase, rows(isPh).unode, 'OM:Acidity');
verifyEqual(testCase, rows(isPh).uname, 'pH');
verifyTrue(testCase, all(strcmp({rows(~isPh).unode}, 'OM:MolarVolumeUnit')), strjoin({rows(~isPh).unode}, ', '));
verifyTrue(testCase, all(strcmp({rows(~isPh).uname}, 'Molar')), strjoin({rows(~isPh).uname}, ', '));
r = did2.convert.roundtrip.check(v1, mine);
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
% CONTROL: another pH unit in v1 is lost, so the comparison reads the unit
v3 = v1;
v3.stimulus_bath.mixture_table = strrep(v1.stimulus_bath.mixture_table, ',OM:Acidity,pH', ',UO:0000000,pH');
verifyNotEqual(testCase, v3.stimulus_bath.mixture_table, v1.stimulus_bath.mixture_table, 'the fixture changed the unit');
r = did2.convert.roundtrip.check(v3, mine);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), describeLost(r));
% CONTROL: a unit not in the table, OM:MolarVolumeUnit under another name
% ("mM"), is written as given (the check off: it is not registered)
did2.schema.cache.strictMode('TermRegistry', false);
v2 = dabBath(tableOf({'mM', 125, 0.125}));
mine2 = bathOutputs(v2);
c = ingredientsOf(formulationOf(mine2));
verifyEqual(testCase, c{1}.concentration.source_unit.node, 'OM:MolarVolumeUnit');
verifyEqual(testCase, c{1}.concentration.source_unit.name, 'mM');
r = did2.convert.roundtrip.check(v2, mine2);
verifyFalse(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), describeLost(r));
end

function testAnAlreadyChEBINodeIsUnchanged(testCase)
% a v1 chemical already under a ChEBI node (Dab's CHEBI:234125 "FE201874" and
% CHEBI:86158 "calcium chloride dihydrate") is not in the table: it is written
% as the registry holds it, and the round trip gives back the same node and
% name, not an NCIm one
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
v1 = dabBath(alreadyChEBI());
[mine, out] = bathOutputs(v1);
verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 1, 'not converted');
subs = substancesOf(mine);
assertEqual(testCase, numel(subs), 2);
verifyEqual(testCase, subs{1}.node, 'CHEBI:234125');
verifyEqual(testCase, subs{1}.name, 'FE201874');
verifyEqual(testCase, subs{2}.node, 'CHEBI:86158');
verifyEqual(testCase, subs{2}.name, 'calcium chloride dihydrate');
back = did2.convert.roundtrip.stimulus_bath(structs(mine));
rows = tableRows(back.stimulus_bath.mixture_table);
verifyEqual(testCase, {rows.node}, {'CHEBI:234125', 'CHEBI:86158'});
verifyEqual(testCase, {rows.name}, {'FE201874', 'calcium chloride dihydrate'});
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyEqual(testCase, lostPaths(r), {'epochid.epochid'}, describeLost(r));
end

function t = mappedChemicals()
% the ten mapped chemicals Dab states in molar (carbogen's Dab row is in
% "saturation", carried before assembly), v1's nodes and names
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0032825,"potassium chloride",0.0035,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0074722,"sodium bicarbonate",0.025,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1165377,"sodium phosphate, monobasic, anhydrous",0.001,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0017725,"D-glucose",0.02,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0724622,"magnesium chloride hexahydrate",0.001,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1098706,arginine-vasopressin,2e-07,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0030095,oxytocin,2e-07,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0218068,relcovaptan,5e-06,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1136571,nelivaptan,1e-06,OM:MolarVolumeUnit,Molar' newline];
end

function t = alreadyChEBI()
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'CHEBI:234125,FE201874,2e-07,OM:MolarVolumeUnit,Molar' newline ...
    'CHEBI:86158,"calcium chloride dihydrate",0.0025,OM:MolarVolumeUnit,Molar' newline];
end

function subs = substancesOf(docs)
% the chemicals' substances, in the formulation's ingredient order
% (edges read with did2.convert.v1read.readDependsOn: either spelling)
f = formulationOf(docs);
ids = did2.convert.v1read.readDependsOn(f, 'Name', '^ingredient_id$');
subs = {};
for j = 1:numel(ids)
    for k = 1:numel(docs)
        if strcmp(char(did2.document.idOf(docs{k})), char(ids(j).document_id))
            subs{end+1} = did2.unittest.helpers.valueCell(docs{k}).substance; %#ok<AGROW>
        end
    end
end
end

function rows = tableRows(raw)
% a mixture_table text's rows {node, name, unode, uname}, the header skipped
rows = struct('node', {}, 'name', {}, 'unode', {}, 'uname', {});
lines = regexp(char(raw), '\r?\n', 'split');
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line); continue; end
    cols = regexp(line, '("([^"]|"")*"|[^,]*)(,|$)', 'tokens');
    cols = cellfun(@(c) unq(c{1}), cols, 'UniformOutput', false);
    if strcmpi(cols{1}, 'ontologyName'); continue; end
    while numel(cols) < 5; cols{end+1} = ''; end %#ok<AGROW>
    rows(end+1) = struct('node', cols{1}, 'name', cols{2}, 'unode', cols{4}, ...
        'uname', cols{5}); %#ok<AGROW>
end
end

function t = unq(t)
t = strtrim(t);
if numel(t) >= 2 && t(1) == '"' && t(end) == '"'
    t = strrep(t(2:end-1), '""', '"');
end
end

function assembleWithTheCheckOff(testCase)
% [bath terms checked, unregistered baths carried] (Jess Haley, 2026-11-30):
% the pass leaves the TermRegistry check as its caller set it, and the
% writer's tables below name chemicals and units the registry does not hold,
% so with the check on they are carried (testWriterBathsRoundTrip). A test of
% how a bath is ASSEMBLED runs the pass with the check off, the condition the
% pass itself imposed until that decision, so its assertions are unchanged.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function testTheEpochAnchoredBathRoundTrips(testCase)
% the epoch and its time below stand for ones epochMint holds, so they are
% built as a migration builds them (did2.convert.sessionLedger 'pass'): where
% membership is stated their sessions are noted
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
% [one bath shape] (Jess Haley, 2026-10-27): once did2.convert.epochMint holds
% the bath's epoch, the anchor names it and the bath round trips with its
% stimulator AND its epoch
assembleWithTheCheckOff(testCase);
for c = {{'Dab one drug', dabBath(oneDrug()), {}}, ...
        {'an ACSF in read units', dabBath(acsfReadUnits()), {}}, ...
        {'Marder anatomical location', marderBath(), {}}}
    [label, v1, known] = c{1}{:};
    [mine, out] = bathOutputs(v1);
    ids = cellfun(@(d) char(did2.document.idOf(d)), mine, 'UniformOutput', false);
    e = epochEntity(v1);
    out.migrated{end+1} = did2.document(e);
    keep = {did2.document.idOf(e)};
    % THE TIME MODEL: [a bath on an epoch names the epoch's time on its
    % clock] (Decided by Jess Haley, 2026-12-02, R4): the epoch holds its
    % time on the bath's clock (did2.convert.epochTime, as the epoch's
    % extents are written), and the bath names it; no anchor is re-pointed
    clk = char(out.deferred_bath_anchors(1).epoch_clock);
    span = [0 10];
    if ~contains(clk, 'dev_local_time'); span = [739321.5 739322]; end
    et = did2.convert.epochTime(char(did2.document.idOf(e)), clk, span(1), span(2), ...
        'SessionId', char(v1.base.session_id), 'CreationTimestamp', char(v1.base.datestamp));
    assertNotEmpty(testCase, et, [label ': premise: the epoch''s time builds']);
    out.migrated{end+1} = did2.document(et);
    keep{end+1} = char(did2.document.idOf(et));
    % the session's shared time the bath named before epochMint is no
    % longer this bath's (it names the epoch's time now)
    ids = setdiff(ids, {char(out.deferred_bath_anchors(1).anchor_id)}, 'stable');
    out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEqual(testCase, out.epoch_mint.bath_anchors_on_epoch_time, 1, label);
    docs = {};
    for k = 1:numel(out.migrated)
        if any(strcmp(char(did2.document.idOf(out.migrated{k})), [ids, keep]))
            docs{end+1} = out.migrated{k}; %#ok<AGROW>
        end
    end
    r = did2.convert.roundtrip.check(v1, docs);
    verifyFalse(testCase, r.carried, label);
    verifyEqual(testCase, sort(lostPaths(r)), sort(known), ...
        sprintf('%s: lost %s', label, describeLost(r)));
    verifyTrue(testCase, any(strcmp(r.matched, 'epochid.epochid')), [label ': the epoch']);
    verifyTrue(testCase, any(strcmp(r.matched, 'depends_on(1).value')), [label ': the stimulator']);
    verifyEmpty(testCase, r.invented, label);
    verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end
end

function testAPhOrOsmolarityRowIsComparedByWhatItStates(testCase)
% [bath ph and osmolarity are formulation fields] (Decided by Jess Haley,
% 2026-10-27): the row's term id and its position are not kept and count
% equal; its number is kept and is compared
% (the ACSF without its carbogen and osm rows, which [Dab bath units are
% Dabrowska's] carries: testAnUnreadUnitCarriesTheBath)
assembleWithTheCheckOff(testCase);
v1 = dabBath(acsfReadUnits());
mine = bathOutputs(v1);
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyTrue(testCase, any(strcmp('stimulus_bath.mixture_table', [r.matched, r.equivalent])));
% another pH: lost
v2 = v1;
v2.stimulus_bath.mixture_table = strrep(v1.stimulus_bath.mixture_table, '"pH",7.4', '"pH",7.2');
r = did2.convert.roundtrip.check(v2, mine);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')));
% the same pH under another term id and at the end of the table: equal
pHrow = sprintf('NCIm:C4048290,"pH",7.4,OM:Acidity,pH\n');
moved = [strrep(v1.stimulus_bath.mixture_table, pHrow, '') ...
    sprintf('NCIT:C45997,"pH",7.4,OM:Acidity,pH\n')];
v3 = v1;
v3.stimulus_bath.mixture_table = moved;
verifyNotEqual(testCase, moved, v1.stimulus_bath.mixture_table, 'the fixture moved the row');
r = did2.convert.roundtrip.check(v3, mine);
verifyFalse(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), ...
    'a moved pH row with another term id counts equal');
end

function testAnUnreadUnitCarriesTheBath(testCase)
% Decided by Jess Haley, 2026-11-03 [Dab bath units are Dabrowska's] (did-schema
% did_v2_go_forward_class_audit.md): a mixture row stated in "osm" (an amount;
% per litre or per kg is not stated) or "saturation" (not a unit) is not read
% by the generic stage: the bath is carried whole as v1 under carry-155
% ([canonical absent only as needs info]); the Dabrowska map states their
% meaning. INVERTED: Dabrowska's ACSF used to convert, its osm row on the
% formulation's osmolarity and its carbogen row an ingredient.
for c = {{'ACSF (both)', acsf(), 2}, ...
        {'saturation only', strrep(acsf(), sprintf('NCIm:C0439186,"osm",0.29,NCIm:C0439186,osm\n'), ''), 1}, ...
        {'osm only', strrep(acsf(), sprintf('NCIm:CL1445492,"carbogen",1,NCIm:C0522534,saturation\n'), ''), 1}}
    [label, table, nRows] = c{1}{:};
    if nRows == 1
        verifyNotEqual(testCase, table, acsf(), [label ': the fixture removed a row']);
    end
    v1 = dabBath(table);
    [mine, out] = bathOutputs(v1);
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 1, label);
    verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 0, label);
    assertEqual(testCase, numel(mine), 1, [label ': not one document, the carry']);
    verifyEqual(testCase, char(mine{1}.get('document_class.schema_version')), 'did_v1', label);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyTrue(testCase, r.carried, label);
    verifyEmpty(testCase, lostPaths(r), describeLost(r));
    n = out.summary.migration_notes.carried_as_v1;
    verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-155')), [label ': no carry-155 note']);
end
end

% ============ [bath concentration prefixes convert to molar] ===============
% Decided by Jess Haley, 2026-11-12 (did-schema did_v2_go_forward_class_audit.md)
% [bath concentration prefixes convert to molar]: an ingredient's concentration
% in a molar unit with a known SI prefix gets its canonical `molar` (arithmetic
% only); a unit that cannot be read so carries the bath for mapping
% (carry-155); an osmolarity in osmoles per litre with a known prefix gets its
% `osmolar`, any other osmolarity unit is a gap in the run's migration report.

function testAPrefixedMolarUnitGetsItsMolar(testCase)
% {unitName, number, molar}
assembleWithTheCheckOff(testCase);
rows = { ...
    'Molar',      0.002,  0.002; ...
    'M',          0.002,  0.002; ...
    'mM',         125,    0.125; ...
    'millimolar', 2.5,    0.0025; ...
    'uM',         10,     1e-5; ...
    [char(181) 'M'], 10,  1e-5; ...
    'micromolar', 3,      3e-6; ...
    'nM',         200,    2e-7; ...
    'pM',         5,      5e-12; ...
    'mmol/L',     1,      1e-3};
v1 = dabBath(tableOf(rows));
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[mine, out] = bathOutputs(v1);
verifyEmpty(testCase, quarantinedBaths(out), 'left quarantined');
verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 0, 'carried');
f = formulationOf(mine);
ing = ingredientsOf(f);
assertEqual(testCase, numel(ing), size(rows, 1), 'one ingredient per row');
for k = 1:size(rows, 1)
    c = ing{k}.concentration;
    label = sprintf('row %d (%s)', k, rows{k, 1});
    verifyEqual(testCase, c.source_numeric, rows{k, 2}, [label ': the number as written']);   % the new numeric shape
    if strcmp(rows{k, 1}, 'Molar')
        % INVERTED 2026-11-30 for this row ([bath units corrected, not
        % synonyms], Decided by Jess Haley): OM:MolarVolumeUnit "Molar" is
        % written as the registered om:molar "molar"; every other spelling
        % under OM:MolarVolumeUnit is not in the table and is kept as written
        verifyEqual(testCase, c.source_unit.node, 'om:molar', [label ': the corrected unit']);
        verifyEqual(testCase, c.source_unit.name, 'molar', [label ': the corrected unit']);
    else
        verifyEqual(testCase, c.source_unit.node, 'OM:MolarVolumeUnit', [label ': the unit as written']);
        verifyEqual(testCase, c.source_unit.name, rows{k, 1}, [label ': the unit as written']);
    end
    assertTrue(testCase, isfield(c, 'molar') && ~isempty(c.molar), [label ': no molar']);
    verifyEqual(testCase, c.molar, rows{k, 3}, 'RelTol', 1e-12, label);
end
verifyEmpty(testCase, did2.convert.migrationReport('gaps', did2.document.idOf(f)), 'no gap');
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.carried);
verifyFalse(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')), describeLost(r));
end

function testAnUnreadableConcentrationUnitCarriesTheBath(testCase)
% a unit that is not molar with a known prefix (a mass per volume, a case
% that makes another unit: MM, a prefix not known: xM) is carried, carry-155
for u = {'mg/mL', 'MM', 'xM', 'percent'}
    label = u{1};
    v1 = dabBath(tableOf({'Molar', 0.1, 0.1; u{1}, 2, []}));
    [mine, out] = bathOutputs(v1);
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 1, label);
    verifyEqual(testCase, out.deferred_bath_resolution.baths_resolved, 0, label);
    assertEqual(testCase, numel(mine), 1, [label ': not one document, the carry']);
    verifyEqual(testCase, char(mine{1}.get('document_class.schema_version')), 'did_v1', label);
    n = out.summary.migration_notes.carried_as_v1;
    verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-155')), [label ': no carry-155 note']);
    ix = find(strcmp(n.ids, v1.base.id), 1);
    assertNotEmpty(testCase, ix, [label ': no note for the bath']);
    verifyTrue(testCase, contains(n.details{ix}, u{1}), [label ': the note does not name the unit']);
end
end

function testANumberWithNoUnitIsAGap(testCase)
assembleWithTheCheckOff(testCase);
v1 = dabBath(tableOf({'Molar', 0.1, 0.1; '', 3, []}));
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[mine, out] = bathOutputs(v1);
verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 0, 'carried');
f = formulationOf(mine);
ing = ingredientsOf(f);
verifyEqual(testCase, ing{2}.concentration.source_numeric, 3);
verifyFalse(testCase, isfield(ing{2}.concentration, 'molar') ...
    && ~isempty(ing{2}.concentration.molar), 'a molar for a number with no unit');
g = did2.convert.migrationReport('gaps', did2.document.idOf(f));
verifyEqual(testCase, {g.field}, {gapNamed(f, 'formulation.value.ingredients(2).concentration.canonical')});
end

function testAnOsmolarityInOsmolesPerLitreGetsItsOsmolar(testCase)
assembleWithTheCheckOff(testCase);
for c = {{'mOsm/L', 290, 0.29}, {'Osm/L', 0.3, 0.3}, {'mOsM', 300, 0.3}, ...
        {'milliosmolar', 280, 0.28}}
    [u, value, expected] = c{1}{:};
    v1 = dabBath([tableOf({'Molar', 0.1, 0.1}) ...
        sprintf('NCIm:C0439186,"osmolarity",%s,,%s\n', num2str(value, 17), u)]);
    did2.convert.migrationReport('begin');
    [mine, out] = bathOutputs(v1);
    verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 0, [u ': carried']);
    f = formulationOf(mine);
    o = did2.unittest.helpers.valueCell(f).osmolarity;
    verifyEqual(testCase, o.source_numeric, value, u);
    assertTrue(testCase, isfield(o, 'osmolar') && ~isempty(o.osmolar), [u ': no osmolar']);
    verifyEqual(testCase, o.osmolar, expected, 'RelTol', 1e-12, u);
    verifyEmpty(testCase, did2.convert.migrationReport('gaps', did2.document.idOf(f)), [u ': a gap']);
    did2.convert.migrationReport('end');
end
end

function testAnOsmolarityInAnotherUnitIsAGap(testCase)
% a bare mOsm says neither per litre nor per kg ([Dab bath units are
% Dabrowska's] says so of "osm", which unreadUnitRows carries); mOsm/kg is an
% osmolality; no unit at all: each is a gap naming the canonical `osmolar`
assembleWithTheCheckOff(testCase);
for u = {'mOsm', 'mOsm/kg', ''}
    v1 = dabBath([tableOf({'Molar', 0.1, 0.1}) ...
        sprintf('NCIm:C0439186,"osmolarity",290,,%s\n', u{1})]);
    did2.convert.migrationReport('begin');
    [mine, out] = bathOutputs(v1);
    label = ['"' u{1} '"'];
    verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_unread_unit, 0, [label ': carried']);
    f = formulationOf(mine);
    o = did2.unittest.helpers.valueCell(f).osmolarity;
    verifyEqual(testCase, o.source_numeric, 290, label);
    verifyFalse(testCase, isfield(o, 'osmolar') && ~isempty(o.osmolar), [label ': an osmolar']);
    g = did2.convert.migrationReport('gaps', did2.document.idOf(f));
    verifyEqual(testCase, {g.field}, {gapNamed(f, 'formulation.value.osmolarity.osmolar')}, label);
    did2.convert.migrationReport('end');
end
end

function t = tableOf(rows)
% a mixture_table of one chemical per row {unitName, number, ~}
t = sprintf('ontologyName,name,value,ontologyUnit,unitName\n');
for k = 1:size(rows, 1)
    node = 'OM:MolarVolumeUnit';
    if isempty(rows{k, 1}); node = ''; end
    t = [t sprintf('NCIm:C00%05d,"chemical %d",%s,%s,%s\n', k, k, ...
        num2str(rows{k, 2}, 17), node, rows{k, 1})]; %#ok<AGROW>
end
end

function f = formulationOf(docs)
f = [];
for k = 1:numel(docs)
    if strcmp(docs{k}.className(), 'formulation')
        f = docs{k}.toStruct();
    end
end
if isempty(f)
    error('testRawV1RoundTripBath:noFormulation', 'No formulation among the bath''s documents.');
end
end

function c = ingredientsOf(f)
c = did2.unittest.helpers.valueCell(f).ingredients;
if isstruct(c)
    c = num2cell(c);
end
c = reshape(c, 1, []);
end

function e = epochEntity(v1)
% the epoch epochMint holds for (session, the bath's epoch string)
epochType = did2.convert.registeredTerm( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
e = did2.build.document('entity', ...
    struct('type', epochType, 'local_identifier', v1.epochid.epochid), ...
    'Id', 'aabb1122ccdd3344_e000000000000ba1', 'SessionId', v1.base.session_id, ...
    'CreationTimestamp', v1.base.datestamp, 'Validate', false);
end

function testEveryWriterFieldIsAccountedFor(testCase)
% the denominator is the writer's document: every leaf is matched, restated,
% equivalent, not set, exempt or one of the known findings, and the ones the
% bath is built from by name
assembleWithTheCheckOff(testCase);
v1 = dabBath(oneDrug());
r = did2.convert.roundtrip.check(v1, bathOutputs(v1));
accounted = [r.matched, r.restated, r.equivalent, r.not_set, r.exempt, lostPaths(r)];
verifyEqual(testCase, numel(accounted), r.fields_inspected);
for p = {'base.id', 'base.session_id', 'base.datestamp', 'depends_on(1).name', ...
        'stimulus_bath.mixture_table', 'document_class.class_name'}
    verifyTrue(testCase, any(strcmp(p{1}, [r.matched, r.equivalent])), ...
        sprintf('%s is not accounted for', p{1}));
end
for p = {'stimulus_bath.location.ontologyNode', 'stimulus_bath.location.name'}
    verifyTrue(testCase, any(strcmp(p{1}, r.restated)), ...
        sprintf('%s is not restated as the generic bath', p{1}));
end
v1 = marderBath();
r = did2.convert.roundtrip.check(v1, bathOutputs(v1));
for p = {'stimulus_bath.location.ontologyNode', 'stimulus_bath.location.name'}
    verifyTrue(testCase, any(strcmp(p{1}, [r.matched, r.equivalent])), ...
        sprintf('%s is not read from the region part''s kind assertion', p{1}));
end
end

% ===================== the switch ======================================

function testTheSwitchListsTheBath(testCase)
names = did2.convert.rawV1Classes();
verifyTrue(testCase, any(strcmp(names, 'stimulus_bath')));
verifyEqual(testCase, did2.convert.rawV1Classes('stimulus_bath'), 'stimulus_bath');
verifyEmpty(testCase, which('did2.convert.migrators.stimulus_bath'), ...
    '+migrators/stimulus_bath.m is back');
end

function testAWholeBathStillDefers(testCase)
% pass 1 alone: the raw bath is quarantined with the deferral, as before, and
% its quarantined source is the untouched v1 document both resolvers read
v1 = dabBath(oneDrug());
out = did2.convert.v1_to_v2({v1}, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, out.quarantine(1).class_name, 'stimulus_bath');
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:needsSessionContext');
verifyTrue(testCase, isequaln(jsondecode(out.quarantine(1).original_body), v1));
end

% ===================== every field accounted for =========================

function testAFieldNoResolverReadsCarriesTheBath(testCase)
v1 = withLocationExtra();
verifyCarriedFor(testCase, v1, 'unplaced: stimulus_bath.location.side');
v1 = dabBath(oneDrug());
v1.stimulus_bath.temperature = 32;
verifyCarriedFor(testCase, v1, 'unplaced: stimulus_bath.temperature');
v1 = dabBath(oneDrug());
v1.epochid.epoch_clock = 'dev_local_time';
verifyCarriedFor(testCase, v1, 'unplaced: epochid.epoch_clock');
v1 = dabBath(oneDrug());
v1.depends_on(end + 1) = struct('name', 'subject_id', 'value', 'subj_1');
verifyCarriedFor(testCase, v1, 'unplaced: depends_on(subject_id)');
v1 = dabBath(oneDrug());
v1.stimulus_bath.mixture_table = struct('ontologyName', 'NCIm:C1098706', 'value', 2e-7);
% INVERTED 2026-10-29 from 'unplaced: stimulus_bath.mixture_table (not text)'
% (no register row): [values no writer produces are malformed] (Jess Haley,
% 2026-10-27, did-schema V_eta_go_forward_class_audit.md) -- the item cites
% carry-120
verifyCarriedFor(testCase, v1, 'unplaced: [carry-120] stimulus_bath.mixture_table (not text)');
v1 = dabBath(oneDrug());
v1.ndi_document = struct('id', 'x', 'type', 'stimulus_bath');
verifyCarriedFor(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: ndi_document.');   % [ndi_document read as base]: its id and type are not base's
end

% ===================== a check that cannot fail proves nothing ===========

function testABathWithNoClockRecordIsCarried(testCase)
% Decided by Jess Haley, 2026-10-26 [one-reading quick answers] Q2 (did-schema
% V_eta_go_forward_class_audit.md): a bath epoch with no clock record is
% carried as v1 instead of defaulting to dev_local_time (carry-157). The
% stimulator has no element_epoch for the bath's epoch here, so the coarse
% pass carries the bath: its round trip is the carry, nothing lost.
v1 = dabBath(oneDrug());
first = did2.convert.v1_to_v2({subjectDoc(), stimulatorDoc(), v1}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
out = resolved(first);
verifyEmpty(testCase, quarantinedBaths(out), 'left quarantined');
verifyEqual(testCase, out.deferred_bath_resolution.baths_carried_no_clock, 1);
mine = {};
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), v1.base.id)
        mine{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
assertEqual(testCase, numel(mine), 1, 'not one document: the carry');
r = did2.convert.roundtrip.check(v1, mine);
verifyTrue(testCase, r.carried, 'not carried');
verifyEmpty(testCase, lostPaths(r), describeLost(r));
n = out.summary.migration_notes.carried_as_v1;
verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-157')), 'no carry-157 note');
end

% ===================== the time model: R4 ================================

function testOnTheTimeModelABathNamesItsEpochsTimeOnItsClock(testCase)
% the epoch and its time below stand for ones epochMint holds, so they are
% built as a migration builds them (did2.convert.sessionLedger 'pass'): where
% membership is stated their sessions are noted
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
% Decided by Jess Haley, 2026-12-02, R4 [a bath on an epoch names the epoch's
% time on its clock] (did-schema #306; built in VH-Lab/DID-matlab#580): on the
% time model's schema did2.convert.epochMint re-points the bath, by
% time_reference_id, at the epoch's time on v1's epoch_clock (here the
% stimulator's element_epoch's dev_local_time: seconds from the epoch, framed
% by it), and the bath round trips with its stimulator AND its epoch
did2.unittest.helpers.timeModelSchema(testCase);
v1 = dabBath(oneDrug());
[mine, out] = bathOutputs(v1);
verifyEmpty(testCase, quarantinedBaths(out), 'left quarantined');
e = epochEntity(v1);
t = did2.convert.epochTime(did2.document.idOf(e), 'dev_local_time', 0, 100, 'Owner', 'stim_1', ...
    'SessionId', v1.base.session_id);
assertNotEmpty(testCase, t, 'no epoch time on dev_local_time');
out.migrated{end+1} = did2.document(e);
out.migrated{end+1} = did2.document(t);
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.epoch_mint.bath_anchors_on_epoch_time, 1, 'not on the epoch''s time');
verifyEqual(testCase, out.epoch_mint.bath_anchors_carried_no_epoch_time, 0, 'carried');
manip = docById(out.migrated, v1.base.id);
assertNotEmpty(testCase, manip, 'the bath''s manipulation is gone');
verifyEqual(testCase, manip.document_class.class_name, 'manipulation');
verifyEqual(testCase, edgeOf(manip, 'time_reference_id'), {did2.document.idOf(t)}, ...
    'the bath does not name the epoch''s time on its clock');
named = docById(out.migrated, did2.document.idOf(t));
assertNotEmpty(testCase, named, 'the epoch''s time is not in the batch');
verifyEqual(testCase, edgeOf(named, 'frame_id'), {did2.document.idOf(e)}, 'the time is not framed by the epoch');
verifyEqual(testCase, edgeOf(named, 'origin_id'), {did2.document.idOf(e)}, 'the time does not count from the epoch');
% the bath's documents, less the session time it no longer names, with its
% epoch and the epoch's time
ids = cellfun(@(d) char(did2.document.idOf(d)), mine, 'UniformOutput', false);
docs = {};
seen = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    id = char(did2.document.idOf(b));
    if any(strcmp(seen, id)); continue; end
    keep = any(strcmp(id, {did2.document.idOf(e), did2.document.idOf(t)})) ...
        || (any(strcmp(id, ids)) && ~strcmp(b.document_class.class_name, 'time_reference'));
    if keep
        docs{end+1} = out.migrated{k}; %#ok<AGROW>
        seen{end+1} = id; %#ok<AGROW>
    end
end
r = did2.convert.roundtrip.check(v1, docs);
verifyFalse(testCase, r.carried, 'carried');
verifyEmpty(testCase, lostPaths(r), describeLost(r));
verifyTrue(testCase, any(strcmp(r.matched, 'epochid.epochid')), 'the epoch');
verifyTrue(testCase, any(strcmp(r.matched, 'depends_on(1).value')), 'the stimulator');
verifyEmpty(testCase, r.invented, 'invented');
verifyEmpty(testCase, r.unplaced, sprintf('unplaced: %s', strjoin(r.unplaced, '; ')));
end

function testOnTheTimeModelABathWithNoOneEpochTimeIsCarried(testCase)
% the epoch and its time below stand for ones epochMint holds, so they are
% built as a migration builds them (did2.convert.sessionLedger 'pass'): where
% membership is stated their sessions are noted
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
% Decided by Jess Haley, 2026-12-02, R4 [a bath on an epoch names the epoch's
% time on its clock]: when the bath's epoch holds no one time on v1's
% epoch_clock, the bath is carried whole as v1 under carry-157, as a bath
% whose epoch has no clock record is ([one-reading quick answers] Q2). Two
% ways: the epoch holds no time on that clock, and it holds two (two devices'
% dev_local_time), so which is the bath's is not decided
did2.unittest.helpers.timeModelSchema(testCase);
for c = {{'no time on the clock', {}}, {'two times on the clock', {'stim_1', 'stim_other'}}}
    [label, owners] = c{1}{:};
    v1 = dabBath(oneDrug());
    [~, out] = bathOutputs(v1);
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    e = epochEntity(v1);
    out.migrated{end+1} = did2.document(e);
    for j = 1:numel(owners)
        t = did2.convert.epochTime(did2.document.idOf(e), 'dev_local_time', 0, 100, 'Owner', owners{j}, ...
            'SessionId', v1.base.session_id);
        out.migrated{end+1} = did2.document(t);
    end
    out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEqual(testCase, out.epoch_mint.bath_anchors_on_epoch_time, 0, [label ': on a time']);
    verifyEqual(testCase, out.epoch_mint.bath_anchors_carried_no_epoch_time, 1, [label ': not carried']);
    mine = {};
    for k = 1:numel(out.migrated)
        if strcmp(char(did2.document.idOf(out.migrated{k})), v1.base.id)
            mine{end+1} = out.migrated{k}; %#ok<AGROW>
        end
    end
    assertEqual(testCase, numel(mine), 1, [label ': not one document: the carry']);
    r = did2.convert.roundtrip.check(v1, mine);
    verifyTrue(testCase, r.carried, [label ': not carried']);
    verifyEmpty(testCase, lostPaths(r), [label ': ' describeLost(r)]);
    n = out.summary.migration_notes.carried_as_v1;
    verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-157')), [label ': no carry-157 note']);
end
end

function testACarriedBathLeavesARegionPartAnotherDocumentNames(testCase)
% VH-Lab/DID-matlab#682. A bath at an anatomical location is about that
% location's region part ([region parts], Jess Haley, 2026-10-21: "one per
% subject and region, shared"), its ids computed from (subject, region, side)
% ([region part ids computed], 2026-11-19), so a treatment_drug on the same
% subject and region writes the same part, and did2.convert.resolveRegionParts
% keeps one copy per id ([duplicate parts merged in DID], 2026-11-17). When
% epochMint then carries the bath whole as v1 (carry-157: its epoch holds no
% one time on its clock, [a bath on an epoch names the epoch's time on its
% clock], 2026-12-02) it drops the documents it assembled for the bath; the
% one shared copy of the part must stay while the treatment still names it,
% and goes with the bath when nothing else does.
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
did2.unittest.helpers.timeModelSchema(testCase);
assembleWithTheCheckOff(testCase);
v1 = marderBath();
loc = v1.stimulus_bath.location;
ids = did2.convert.regionPartIds('subj_1', ...
    struct('node', loc.ontologyNode, 'name', ''), []);
partIds = {ids.part, ids.kind, ids.relation};
for c = {{'shared with a treatment_drug', true}, {'the bath''s alone', false}}
    [label, shared] = c{1}{:};
    batch = [fixtureBatch(), {v1}];
    if shared
        batch{end+1} = drugOnTheBathsRegion(loc); %#ok<AGROW>
    end
    out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
    out = resolved(out);
    verifyEmpty(testCase, quarantinedBaths(out), [label ': left quarantined']);
    out = did2.convert.resolveRegionParts(out, 'Validate', false, 'TargetVersion', 'did_v2');
    for j = 1:numel(partIds)
        assertEqual(testCase, countOf(out.migrated, partIds{j}), 1, ...
            sprintf('%s: premise: one copy of %s after the merge', label, partIds{j}));
    end
    % the bath's epoch, holding no time on its clock: the bath is carried
    out.migrated{end+1} = did2.document(epochEntity(v1));
    out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
    assertEqual(testCase, out.epoch_mint.bath_anchors_carried_no_epoch_time, 1, ...
        [label ': premise: the bath is carried']);
    b = docById(out.migrated, v1.base.id);
    assertNotEmpty(testCase, b, [label ': the carried bath is gone']);
    verifyEqual(testCase, b.document_class.schema_version, 'did_v1', [label ': not carried as v1']);
    if shared
        t = docById(out.migrated, 'td_on_bath_region');
        assertNotEmpty(testCase, t, [label ': the treatment is gone']);
        verifyEqual(testCase, edgeOf(t, 'entity_id'), {ids.part}, ...
            [label ': premise: the treatment is about the shared part']);
        for j = 1:numel(partIds)
            verifyEqual(testCase, countOf(out.migrated, partIds{j}), 1, ...
                sprintf('%s: %s is dropped while the treatment names it', label, partIds{j}));
        end
    else
        for j = 1:numel(partIds)
            verifyEqual(testCase, countOf(out.migrated, partIds{j}), 0, ...
                sprintf('%s: %s stays though only the carried bath was about it', label, partIds{j}));
        end
    end
    % no v2 document names a part document that is not in the batch
    bad = danglingEdges(out.migrated, partIds);
    verifyEmpty(testCase, bad, sprintf('%s: orphaned: %s', label, strjoin(bad, '; ')));
end
end

function testABrokenAssemblyIsReportedLost(testCase)
% a concentration changed
assembleWithTheCheckOff(testCase);
v1 = dabBath(oneDrug());
docs = structs(bathOutputs(v1));
for k = 1:numel(docs)
    if strcmp(docs{k}.document_class.class_name, 'formulation')
        ing = did2.unittest.helpers.valueCell(docs{k}).ingredients;
        % the new numeric shape: what the source wrote is source_numeric
        if iscell(ing)
            ing{1}.concentration.source_numeric = 1e-6;
        else
            ing(1).concentration.source_numeric = 1e-6;
        end
        c = did2.unittest.helpers.valueCell(docs{k});
        c.ingredients = ing;
        docs{k} = did2.unittest.helpers.withValueCell(docs{k}, c, 'formulation');   % either layout
    end
end
r = did2.convert.roundtrip.check(v1, docs);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.mixture_table')));

% a chemical dropped: the formulation names a document that was not emitted
v1 = dabBath(twoDrugs());
docs = structs(bathOutputs(v1));
keep = true(1, numel(docs));
for k = 1:numel(docs)
    if strcmp(docs{k}.document_class.class_name, 'chemical')
        keep(k) = false;
        break;
    end
end
r = did2.convert.roundtrip.check(v1, docs(keep));
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);

% the region part's kind assertion dropped (the bath at an anatomical location
% is about that location's region part, [region part ids computed]): the
% anatomical location is reported lost
v1 = marderBath();
docs = structs(bathOutputs(v1));
verifyFalse(testCase, any(cellfun(@(d) strcmp(d.document_class.class_name, 'observation'), docs)), ...
    'a bath at an anatomical location writes its region part, not a site observation');
keep = ~cellfun(@(d) strcmp(d.document_class.class_name, 'assertion'), docs);
verifyEqual(testCase, nnz(~keep), 1, 'one kind assertion');
r = did2.convert.roundtrip.check(v1, docs(keep));
verifyTrue(testCase, any(strcmp(lostPaths(r), 'stimulus_bath.location.ontologyNode')));
end

function testADifferentSourceIsReportedLost(testCase)
assembleWithTheCheckOff(testCase);
v1 = dabBath(oneDrug());
mine = bathOutputs(v1);
v1.base.datestamp = '2025-01-01T00:00:00.000Z';
v1.stimulus_bath.location.name = 'water bath';
r = did2.convert.roundtrip.check(v1, mine);
verifyFalse(testCase, r.ok);
verifyEqual(testCase, sort(lostPaths(r)), sort({'base.datestamp', ...
    'epochid.epochid', 'stimulus_bath.location.name'}));
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
assembleWithTheCheckOff(testCase);
v1 = dabBath(oneDrug());
mine = bathOutputs(v1);
other = bathOutputs(marderBath());
isForm = cellfun(@(d) strcmp(char(d.get('document_class.class_name')), 'formulation'), other);
r = did2.convert.roundtrip.check(v1, [mine, other(find(isForm, 1))]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== helpers =========================================

function [mine, out] = bathOutputs(v1)
% pass 1 on the stimulator, its subject and the bath, then the coarse pass;
% the bath's documents are the ones that pass appended, or its carry
batch = [fixtureBatch(), {v1}];
first = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
out = resolved(first);
n = numel(first.migrated);
mine = out.migrated(n + 1:end);
if isempty(mine)
    for k = 1:numel(out.migrated)
        if strcmp(char(did2.document.idOf(out.migrated{k})), v1.base.id)
            mine = out.migrated(k);
        end
    end
end
end

function out = resolved(out)
out = did2.convert.resolveDeferredBaths(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function b = docById(docs, id)
% the struct of the first document in DOCS whose base.id is ID ([] when none)
b = [];
for k = 1:numel(docs)
    if strcmp(char(did2.document.idOf(docs{k})), id)
        b = docs{k}.toStruct();
        return;
    end
end
end

function ids = edgeOf(b, name)
% the ids b's depends_on edge NAME names (either spelling)
ids = {};
deps = did2.convert.v1read.readDependsOn(b, 'Name', ['^' name '$']);
for k = 1:numel(deps)
    if ~isempty(deps(k).document_id); ids{end+1} = char(deps(k).document_id); end %#ok<AGROW>
end
end

function q = quarantinedBaths(out)
q = {};
for k = 1:numel(out.quarantine)
    if strcmp(out.quarantine(k).class_name, 'stimulus_bath')
        q{end+1} = out.quarantine(k).reason; %#ok<AGROW>
    end
end
end

function verifyCarriedFor(testCase, v1, part)
out = did2.convert.v1_to_v2([fixtureBatch(), {v1}], 'Validate', false, 'TargetVersion', 'did_v2');
label = sprintf('stimulus_bath (%s)', part);
verifyEmpty(testCase, quarantinedBaths(out), [label ': deferred, not carried']);
hit = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), v1.base.id)
        hit = out.migrated{k}.toStruct();
    end
end
assertNotEmpty(testCase, hit, [label ': not emitted']);
verifyEqual(testCase, hit.document_class.schema_version, 'did_v1', label);
hit.document_class = rmfield(hit.document_class, 'schema_version');
verifyTrue(testCase, isequaln(hit, v1), [label ': not the untouched v1 source']);
n = out.summary.migration_notes.carried_as_v1;
ix = find(strcmp(n.ids, v1.base.id), 1);
assertNotEmpty(testCase, ix, [label ': no carried_as_v1 note']);
verifyTrue(testCase, contains(n.details{ix}, part), ...
    sprintf('%s: the note does not name it: %s', label, n.details{ix}));
end

function p = lostPaths(r)
p = {};
if ~isempty(r.lost)
    p = {r.lost.path};
end
end

function s = describeLost(r)
s = strjoin(lostPaths(r), '; ');
end

function c = structs(docs)
c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
end

function b = fixtureBatch()
% the stimulator element (as corpus Dab holds it: an ndi.probe on its
% subject, no underlying element), its subject, and its element_epoch for
% the baths' epoch: the clock record the bath is anchored on. Without it the
% bath is carried, carry-157 ([one-reading quick answers] Q2, Jess Haley,
% 2026-10-26: testABathWithNoClockRecordIsCarried)
b = {subjectDoc(), stimulatorDoc(), stimulatorEpochDoc()};
end

function v1 = stimulatorEpochDoc()
% ndi.element's element_epoch of the stimulator for the baths' epoch
% (element_epoch.json + epochid.json + base.json, the writer's clock and
% t0_t1 for one clock)
tpl = loadTemplate('element_epoch');
v1 = withBase(tpl, 'stim_1_epoch', '');
v1.depends_on = tpl.depends_on;
v1.depends_on(1).value = 'stim_1';
v1.files = tpl.files;
v1.epochid = struct('epochid', BATH_EPOCH());
v1.element_epoch = tpl.element_epoch;
v1.element_epoch.epoch_clock = 'dev_local_time';
v1.element_epoch.t0_t1 = [0; 100];
v1 = jsondecode(jsonencode(v1));
end

function e = BATH_EPOCH()
e = 'epoch_4126945aee4e93b1_40d01af895f1e3f6';
end

function v1 = subjectDoc()
tpl = loadTemplate('subject');
v1 = withBase(tpl, 'subj_1', '');
v1.subject = tpl.subject;
v1.subject.local_identifier = 'rat_17@dabrowska.lab';
v1 = jsondecode(jsonencode(v1));
end

function v1 = stimulatorDoc()
tpl = loadTemplate('element');
v1 = withBase(tpl, 'stim_1', '');
v1.depends_on = tpl.depends_on;
v1.depends_on(strcmp({v1.depends_on.name}, 'underlying_element_id')).value = [];
v1.depends_on(strcmp({v1.depends_on.name}, 'subject_id')).value = 'subj_1';
v1.element = tpl.element;
v1.element.ndi_element_class = 'ndi.probe.timeseries.stimulator';
v1.element.name = 'bath_230831_BNSTIII_b';
v1.element.reference = 1;
v1.element.type = 'stimulator';
v1.element.direct = true;
v1 = jsondecode(jsonencode(v1));
end

function v1 = bathDoc(id, location, mixtureTable)
% stimulusDocMaker.createBathDocs / marderbath: the template's block filled,
% the epochid block, session.newdocument()'s base, stimulus_element_id
tpl = loadTemplate('stimulus_bath');
v1 = withBase(tpl, id, '');
v1.depends_on = tpl.depends_on;
v1.depends_on(1).value = 'stim_1';
v1.epochid = struct('epochid', BATH_EPOCH());
v1.stimulus_bath = struct('location', location, 'mixture_table', mixtureTable);
v1 = jsondecode(jsonencode(v1));
end

function v1 = dabBath(mixtureTable)
v1 = bathDoc('bath_dab_1', struct('ontologyNode', 'NCIm:C0179246', ...
    'name', 'Baths, Water, Laboratory'), mixtureTable);
end

function v1 = marderBath()
% marderbath: an anatomical bath target ("lower", UBERON:8910010) named by
% ndi.database.fun.uberon_ontology_lookup (the label here stands for it), and
% a marder_mixtures.json saline
v1 = bathDoc('bath_marder_1', struct('ontologyNode', 'UBERON:8910010', ...
    'name', 'lower bath compartment'), ...
    ['ontologyName,name,value,ontologyUnit,unitName' newline ...
     'NCIm:C0037494,"sodium chloride",0.44,OM:MolarVolumeUnit,Molar' newline ...
     'NCIm:C0032825,"potassium chloride",0.011,OM:MolarVolumeUnit,Molar' newline]);
end

function v1 = withLocationExtra()
v1 = dabBath(oneDrug());
v1.stimulus_bath.location.side = 'left';
end

function t = oneDrug()
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C1098706,arginine-vasopressin,2e-07,OM:MolarVolumeUnit,Molar' newline];
end

function t = twoDrugs()
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C0078080,"d(CH2)5(1),Tyr(Me)(2),Arg(8)]-vasopressin",1e-06,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1098706,"arginine-vasopressin",2e-07,OM:MolarVolumeUnit,Molar' newline];
end

function t = acsf()
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'NCIm:C0037494,"sodium chloride",0.1225,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0032825,"potassium chloride",0.0035,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0074722,"sodium bicarbonate",0.025,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C1165377,"sodium phosphate, monobasic, anhydrous",0.001,OM:MolarVolumeUnit,Molar' newline ...
    'CHEBI:86158,"calcium chloride dihydrate",0.0025,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0017725,"D-glucose",0.02,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C0724622,"magnesium chloride hexahydrate",0.001,OM:MolarVolumeUnit,Molar' newline ...
    'NCIm:C4048290,"pH",7.4,OM:Acidity,pH' newline ...
    'NCIm:CL1445492,"carbogen",1,NCIm:C0522534,saturation' newline ...
    'NCIm:C0439186,"osm",0.29,NCIm:C0439186,osm' newline];
end

function t = registeredSaline()
% one row whose chemical and unit the term registry holds (did-schema main
% 6257fff8: CHEBI:26710 "sodium chloride", om:molar "molar")
t = ['ontologyName,name,value,ontologyUnit,unitName' newline ...
    'CHEBI:26710,"sodium chloride",0.125,om:molar,molar' newline];
end

function t = acsfReadUnits()
% the ACSF without its carbogen ("saturation") and osm ("osm") rows, which the
% generic stage does not read ([Dab bath units are Dabrowska's])
t = strrep(strrep(acsf(), ...
    sprintf('NCIm:CL1445492,"carbogen",1,NCIm:C0522534,saturation\n'), ''), ...
    sprintf('NCIm:C0439186,"osm",0.29,NCIm:C0439186,osm\n'), '');
end

function t = acsfWithDrug()
t = [acsf() 'NCIm:,"d(CH2)5(1), D-Tyr(2), Thr(4), Orn(8), des-Gly-NH2(9)]-Vasotocin trifluoroacetate salt",4e-07,OM:MolarVolumeUnit,Molar' newline];
end

function v1 = withBase(tpl, id, name)
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = '4126945ae90c6c73_40de7029ad63f253';
v1.base.name = name;
v1.base.datestamp = '2025-09-25T18:22:09.689Z';
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end

function g = gapNamed(doc, path)
% the gap PATH (written as on today's nested schema) as did2.build names it
% for DOC on the schema in use (did2.build.gapPath; did-schema #414)
if isa(doc, 'did2.document'); doc = doc.toStruct(); end
[~, kind] = did2.convert.statementKind(doc);
g = did2.build.gapPath(path, char(doc.document_class.class_name), 'ValueKind', kind);
end

function v1 = drugOnTheBathsRegion(loc)
% NDI's writer shape for treatment_drug (+setup/+NDIMaker/treatmentMaker.m
% create_treatment_drug_doc, as testRegionParts drugAt): the bath's subject,
% session and anatomical location
v1 = struct();
v1.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_1'});
v1.base = struct('id', 'td_on_bath_region', 'session_id', '4126945ae90c6c73_40de7029ad63f253', ...
    'name', '', 'datestamp', '2025-09-24T18:22:09.689Z');
v1.treatment_drug = struct('mixture_table', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'location_ontologyNode', loc.ontologyNode, 'location_name', loc.name);
end

function n = countOf(docs, id)
n = sum(cellfun(@(d) strcmp(char(did2.document.idOf(d)), id), docs));
end

function bad = danglingEdges(docs, ids)
% '<document id> -> <edge name> = <id>' for each depends_on edge of a v2
% document in DOCS naming one of IDS when no document in DOCS holds it (a v1
% document carried whole keeps its edges, [carried documents may point at
% converted ones], so only v2 documents are read)
have = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
bad = {};
for k = 1:numel(docs)
    b = docs{k}.toStruct();
    if isfield(b.document_class, 'schema_version') && strcmp(b.document_class.schema_version, 'did_v1')
        continue;
    end
    deps = did2.convert.v1read.readDependsOn(b);
    for j = 1:numel(deps)
        id = char(deps(j).document_id);
        if ~any(strcmp(ids, id)) || any(strcmp(have, id)); continue; end
        bad{end+1} = sprintf('%s -> %s = %s', char(did2.document.idOf(b)), ...
            char(deps(j).name), id); %#ok<AGROW>
    end
end
end
