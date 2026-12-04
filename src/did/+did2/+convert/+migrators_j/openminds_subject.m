function v2Body = openminds_subject(preBody)
%OPENMINDS_SUBJECT Brainstorm-J migrator: did_v1 openminds_subject -> an `assertion`
%   with value kind `term`.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%   Brainstorm J does NOT store the bundled openMINDS document (J:92): it is
%   redundant with, and decomposes into, component assertions on the subject.
%   openMINDS survives as vocabulary (the terms) + a query-time projection,
%   never as a stored bundle.
%
%   In the corpus each `openminds_subject` is a SINGLE openMINDS controlled-term
%   entity about a subject -- a `Species`, `Strain`, `GeneticStrainType`, or
%   `BiologicalSex` -- carrying its ontology id in `fields.preferredOntologyIdentifier`
%   and pointing at the subject via the `subject_id` dependency. Each therefore
%   becomes ONE `assertion` (value kind `term`) on that subject (a subject typically has
%   several: species + strain + sex ...). The openMINDS entity `type` names the
%   asserted `variable` (species/strain/sex -- the D9 kind-variables); the
%   ontology id + label are the term `value`. 1 -> 1.
%
%   (openminds_element / openminds_stimulus decompose the same way, but onto the
%   element-/stimulus-subject, so they are handled with the element retirement /
%   stimulus phases where those referents become subjects.)
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-30; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (metadata/openminds_subject.json + openminds.json +
%   base.json at the locked NDI-matlab `main`, 441530d; written by
%   ndi.database.fun.openMINDSobj2ndi_document with dependency type 'subject':
%   the `openminds` block, an empty `openminds_subject` block, the
%   `subject_id` edge, and the `openminds` / `openminds_<n>` edges to its
%   openMINDS children). Its blocks are snake_case already (`fields` is nested
%   and never renamed), so the raw read changes nothing the assertion holds.
%   The `openminds_<n>` edges are not written to the assertion, as before; they
%   are accounted for because NDI's second pass reads them from the v1 input
%   (ndi.migrate.internal.subjectStrainAssembly, which assembles a Strain's
%   children). What the renamed path would have discarded is carried,
%   carry-100, [rename clashes are malformed]; a block, base field or edge outside the template, or
%   anything in the empty `openminds_subject` block (a DID-side fixture shape
%   that holds the openMINDS fields there is still read, when there is no
%   `openminds` block), carries the document whole as v1 (private/jRawAccount,
%   jRawCarry; [fields outside the template are malformed], carry-100). A
%   carry is the untouched v1 source. did2.convert.roundtrip.openminds_subject
%   rebuilds the v1 document; testRawV1RoundTripOpenminds compares the two.

arguments
    preBody (1,1) struct
end

% THE RAW READ (see READS RAW v1 above)
src = preBody;
OPENMINDS = {'openminds_type', 'matlab_type', 'openminds_id', 'fields'};
if isfield(preBody, 'openminds') && isstruct(preBody.openminds)
    read = struct('openminds', {OPENMINDS}, 'openminds_subject', {{}});
else
    read = struct('openminds_subject', {OPENMINDS});
end
[preBody, collision, unplaced] = jRawAccount(src, read, {'^subject_id$', '^openminds(_\d+)?$'});
if jRawCarry('openminds_subject', src, collision, unplaced, 'carry-100')
    v2Body = {src};
    return;
end

block = struct();
if isfield(preBody, 'openminds') && isstruct(preBody.openminds)
    block = preBody.openminds;                 % the openMINDS mixin holds the data
elseif isfield(preBody, 'openminds_subject') && isstruct(preBody.openminds_subject)
    block = preBody.openminds_subject;
end

variable = variableForType(jGetChar(block, 'openminds_type'));

flds = struct();
if isfield(block, 'fields') && isstruct(block.fields); flds = block.fields; end
node = firstNonEmpty( ...
    jGetChar(flds, 'preferredOntologyIdentifier'), ...
    jGetChar(flds, 'ontologyIdentifier'), ...
    jGetChar(flds, 'interlexIdentifier'), ...
    jGetChar(flds, 'alternateIdentifier'));
% The name is the v1 openMINDS `fields.name`; jOntologyTerm writes a node the
% term registry holds with its REGISTERED name instead (did2.convert.registeredTerm),
% because did2.schema.termRegistered matches node and exact name. So Dab's
% Strain "SD" (RRID:RGD_70508) is written "Sprague-Dawley" and "WI"
% (RRID:RGD_13508588) "Wistar rat": Decided by Jess Haley, 2026-11-30 [rat
% strains named as RGD names them] (did-schema did_v2_go_forward_class_audit.md;
% VH-Lab/DID-matlab#486). The round trip compares the name by node.
% [bare taxon number read as NCBITaxon] (Decided by Jess Haley, 2026-11-30,
% did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/
% did-schema#378 item (i) D1): a bare-digit openMINDS Species identifier
% (Soph's "9669") is read as NCBITaxon:<digits>
% (did2.convert.openmindsSpeciesNode); any other node is kept as written
node = did2.convert.openmindsSpeciesNode(node, jGetChar(block, 'openminds_type'));
valueTerm = jOntologyTerm(node, jGetChar(flds, 'name'));

% A NODE FROM THE openMINDS IRI. Decided by Jess Haley, 2026-11-19 [openMINDS
% ids rebuild the subject terms] (did-schema did_v2_go_forward_class_audit.md;
% Waltham-Data-Science/did-schema#212): "the GeneticStrainType terms with an
% openMINDS instance IRI but no ontology node ... resolve their node from the
% openMINDS IRI in the migrator: wildtype to BAO:0000089, transgenic to
% OBI:1000048"; [knockin is NCIT Knock-in]: knockin to NCIT:C22492. A term
% that names a node of its own keeps it; the table is
% did2.convert.openmindsInstanceNode, and the term is written as the registry
% writes it (its registered label when the registry holds the node). The id
% then rebuilds from that node (did2.convert.openmindsIdRebuilds), so the
% document converts instead of being carried (carry-116).
if isempty(node)
    [irNode, irName] = did2.convert.openmindsInstanceNode( ...
        jGetChar(block, 'openminds_id'), jGetChar(block, 'openminds_type'));
    if ~isempty(irNode)
        node = irNode;
        valueTerm = jOntologyTerm(irNode, irName);
    end
end

% [openMINDS subject leftovers] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): the term's definition and synonyms are not
% stored (read back from the term) and `matlab_type` is notation; "a controlled
% term's `openminds_id` is rebuilt from the term through the registry's
% `equivalent` list ([term equivalents recorded]), and a document whose id does
% not rebuild is carried; a lab-made strain's `openminds_id` goes on the strain
% entity's `global_identifier` as `openminds:<id>`". Pass 1 mints no strain
% entity for an openMINDS subject document (it writes one term assertion); NDI's
% second pass (ndi.migrate.internal.subjectStrainAssembly, NDI-matlab a24ee16a,
% #1107) mints the strain entity from that assertion and writes a lab-made
% strain's id on its `global_identifier`. So a lab-made strain (a Strain with no
% ontology node) converts like any other subject document, and its id is NOT
% checked against the registry here: the decision's build order was "NDI-matlab
% ... first, then DID-matlab (stop carrying ...)". A controlled term's id
% rebuilds through the registry's `equivalent` list, or (a GeneticStrainType
% instance with a decided node, A NODE FROM THE openMINDS IRI above) from that
% node (did2.convert.openmindsIdRebuilds); a controlled term that states an id
% that does not rebuild is carried (register row carry-116).
omId = jGetChar(block, 'openminds_id');
isLabStrain = strcmp(lower(typeSuffix(jGetChar(block, 'openminds_type'))), 'strain') ...
    && isempty(node);
% [openMINDS minted ids are an accepted loss] (Decided by Jess Haley,
% 2026-11-19; Waltham-Data-Science/did-schema#212): a per-document minted id
% (`<Type>/<uuid>`, did2.convert.openmindsMintedId) is an artifact: the
% document converts to its term assertion, no global_identifier is written
% for the id, and the whole-batch round trip lists it as an accepted loss. No
% strain entity is minted per id (NDI's second pass keeps one per strain).
isMinted = did2.convert.openmindsMintedId(omId, jGetChar(block, 'openminds_type'));
if ~isempty(strtrim(omId)) && ~isLabStrain && ~isMinted ...
        && ~did2.convert.openmindsIdRebuilds(node, omId)
    % carry-register: carry-116
    did2.convert.reportNote('carried_as_v1', 'openminds_subject', char(did2.document.idOf(preBody)), ...
        sprintf(['[carry-116] awaiting_home: openminds_id "%s" does not rebuild from ' ...
        'term "%s" through the registry''s equivalent list ([openMINDS subject ' ...
        'leftovers])'], omId, node));
    v2Body = {src};   % a carry is the untouched v1 source
    return;
end

% A STRAIN WITH NO ONTOLOGY NODE WHOSE NAME IS NOT REGISTERED. Decided by Jess
% Haley, 2026-12-01 [Dab Cre subjects carried until the import] (did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486, #568): with the
% term check on in v1_to_v2, "the 115 Dab `openminds_subject` documents whose
% strain is a name-only Cre line ("OTR-IRES-Cre" 56, "AVP-Cre" 49, "CRF-Cre"
% 10) are carried whole as v1 under a document-scoped carry row until the Dab
% import maps them; nothing unregistered is written". A name-only Strain term
% (after jOntologyTerm, which gives a name registered with a node its node)
% that the term registry does not hold is carried: the untouched v1 source,
% with a `carried_as_v1` note citing carry-182. The carry is made exactly
% where did2.build would refuse the term: with strictMode('TermRegistry') on
% (armed by default; v1_to_v2 leaves it as the caller set it, #568), on a
% schema whose term registry does not hold it (did2.schema.termRegistered, the
% test the builder's checkTerm makes). With the check off the term is written
% by name, as the caller asked, and the document converts as below (as
% carry-180 does for a bath: did2.convert.resolveDeferredBaths carries a bath
% only on the builder's refusal).
if isLabStrain
    [refused, why] = strainTermRefused(valueTerm);
    if refused
        % carry-register: carry-182
        did2.convert.reportNote('carried_as_v1', 'openminds_subject', char(did2.document.idOf(preBody)), ...
            ['[carry-182] needs_mapping: the Strain "' jGetChar(flds, 'name') '" names ' ...
            'no ontology node and its name is not a registered term (' why '); the ' ...
            'document is carried whole as v1 until the dataset''s import maps it ' ...
            '([Dab Cre subjects carried until the import])']);
        v2Body = {src};   % a carry is the untouched v1 source
        return;
    end
end

% A STRAIN WITH NO ONTOLOGY NODE. Decided by Jess Haley, 2026-11-30 [Dab Cre
% lines carry row] (did-schema did_v2_go_forward_class_audit.md;
% VH-Lab/DID-matlab#486): carry-178, a field-scoped `needs_mapping` row "for
% an openMINDS Strain with no ontology node (Dab's OTR-IRES-Cre, AVP-Cre,
% CRF-Cre): the subject converts, its strain term is written by name only, and
% the Dab import supplies the node" (after [Dab Cre lines wait for the
% import]). Since [Dab Cre subjects carried until the import] (above) a
% name-only Strain converts only when did2.build would not refuse its term
% (a staged term, named with no node; the check off; or a schema with no term
% registry). The document then converts; the field the row names,
% `openminds.fields.ontologyIdentifier`, is held in the run's migration report
% as a carried field ([one-field carry in the migration report]), its value
% as v1 wrote it. A Strain whose node is read (an ontology identifier of any
% of the four fields above) records nothing.
if isLabStrain
    % carry-register: carry-178
    did2.convert.migrationReport('carriedField', char(did2.document.idOf(preBody)), ...
        'openminds_subject', 'openminds.fields.ontologyIdentifier', ...
        v1OntologyIdentifier(flds), '[carry-178]', ...
        sprintf(['needs_mapping: the Strain "%s" names no ontology node; its ' ...
        'strain term is written by name only until the dataset''s import ' ...
        'supplies the node ([Dab Cre lines carry row])'], jGetChar(flds, 'name')));
end

% An `assertion` with value kind `term`: timeless (no method/interaction).
% did-schema #88: an `assertion` (value kind `term`) built through did2.build, id preserved.
body = jStatement(preBody, 'assertion', jSubjectOf(preBody, {'subject_id'}), ...
    variable, valueTerm, 'Id', char(did2.document.idOf(preBody)), 'ValueKind', 'term');
v2Body = body;
end

% ===================== local helpers ===================================

function variable = variableForType(omType)
%VARIABLEFORTYPE The asserted variable named by the openMINDS entity type. The
%   type is a URL/identifier ending in the entity name (.../types/Species). Known
%   subject kinds map to the D9 kind-variable label; anything else falls back to
%   a de-camel-cased suffix so no assertion is silently mis-named.
suffix = lower(typeSuffix(omType));
switch suffix
    case 'species';           name = 'species';
    case 'strain';            name = 'strain';
    case 'geneticstraintype'; name = 'genetic strain type';
    case 'biologicalsex';     name = 'biological sex';
    case 'sex';               name = 'biological sex';
    case 'phenotype';         name = 'phenotype';
    otherwise;                name = deCamel(typeSuffix(omType));
end
variable = jOntologyTerm('', name);
if strcmp(suffix, 'strain')
    % NCIT:C14419 "Organism Strain" (Jess Haley, 2026-11-03, "Ok on those other
    % 2 from the first batch", docs/V2_PLAN.md G96 group B), registered; the
    % bare label 'strain' before
    variable = did2.convert.registeredTerm('NCIT:C14419', 'Organism Strain');
end
end

function s = typeSuffix(omType)
s = char(omType);
if isempty(s); s = 'openminds entity'; return; end
parts = strsplit(s, {'/', '#', ':'});
parts = parts(~cellfun('isempty', parts));
if ~isempty(parts); s = parts{end}; end
end

function out = deCamel(s)
%DECAMEL "GeneticStrainType" -> "genetic strain type".
s = char(s);
out = lower(strtrim(regexprep(s, '([a-z0-9])([A-Z])', '$1 $2')));
if isempty(out); out = 'openminds entity'; end
end

function v = v1OntologyIdentifier(flds)
%V1ONTOLOGYIDENTIFIER `fields.ontologyIdentifier` as v1 wrote it ('' when the
%   Strain's fields do not hold it).
v = '';
if isfield(flds, 'ontologyIdentifier')
    v = flds.ontologyIdentifier;
end
end

function [tf, why] = strainTermRefused(t)
%STRAINTERMREFUSED Would did2.build refuse the name-only Strain term T? True
%   when strictMode('TermRegistry') is on, the schema has a term registry, and
%   did2.schema.termRegistered says the registry does not hold T (a name-only
%   term passes only as a STAGED term; a name the registry holds with a node
%   has been given that node by jOntologyTerm already). The same three tests
%   did2.build's checkTerm makes. WHY is termRegistered's reason ('' when TF
%   is false).
tf = false;
why = '';
if ~did2.schema.cache.strictMode('TermRegistry')
    return;
end
ix = did2.schema.termIndex();
if ~ix.present
    return;
end
[registered, why] = did2.schema.termRegistered(t, ix);
tf = ~registered;
end

function s = firstNonEmpty(varargin)
s = '';
for k = 1:numel(varargin)
    if ~isempty(varargin{k}); s = varargin{k}; return; end
end
end
