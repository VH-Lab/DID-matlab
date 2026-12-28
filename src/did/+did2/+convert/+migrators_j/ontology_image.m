function v2Body = ontology_image(preBody)
%ONTOLOGY_IMAGE Brainstorm-J migrator: did_v1 ontology_image, dispatched ON SHAPE.
%   The current NDI shape (`ontology_nodes` + an `ontologyTableRow_id` edge + the
%   `ngrid` raster) is CARRIED WHOLE AS v1, `needs_mapping`, carry-124 (Decided by
%   Jess Haley, 2026-10-29, [ngrid with no statement carried] and [vintage-B
%   ontologyImage cases], did-schema `did_v2_go_forward_class_audit.md`): a table
%   row is not a subject, so no generic pass can fill a statement's `entity_id`
%   edge without minting the husk the image_stack guard exists to stop. carry-124
%   is resolved by each dataset's import, which names the statement the image's
%   values belong to (did-schema carry register: `resolved_by` "each dataset's
%   import"); no generic pass, in DID-matlab or in NDI's second pass, builds the
%   raster for this shape. The legacy
%   `ontology_name` + `ontology_region` shape (which the correction below shows has
%   never existed in NDI) would migrate 1 -> 2 to an `observation` with value kind
%   `term` about the element's entity + a session anchor (with an `ngrid` raster,
%   1 -> 3: an `observation` with value kind `intensity` + a sampled_body + the
%   anchor). Any third shape ERRORS rather than emitting.
%   The raster and the provenance edge are carried with the document (#47).
%
%   THIS SUMMARY LINE READ ONLY "did_v1 ontology_image." until 2026-08-12 -- a
%   placeholder that said nothing, in a file whose whole point is that the dispatch
%   is the interesting part. The body below was already correct and is unchanged.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   did-schema #88 (2026-10-21), READ BEFORE THE HISTORY BELOW. Where the text
%   below says `term_observation` / `image_observation`, #88 emits DIRECTION  (pre-#88)
%   classes with ONE value-kind mixin: the region is an `observation` with the
%   `term` value kind, and the raster (#73 review item 51: an ontologyImage's
%   pixels are an ordinary numeric image) an `observation` with the
%   `intensity` value kind, body-backed by a `sampled_body`. A document with no
%   subject passes through whole (#88 requires `entity_id`). Vintage B still
%   passes through; the subject-bearing raster arm is unchanged in reach.
%
%   2026-10-21, [ontology image is an observation of its region] (Jess Haley):
%   the raster arm no longer emits the term observation. It is ONE intensity
%   observation (variable NCIT:C221750, the source id) carrying the ontology
%   node as a condition (NCIT:C13717 for a UBERON area, for pathSPromotion to
%   promote onto the region part), plus its sampled_body and the anchor: 1 -> 3.
%   (A non-area node: see 2026-12-03 below; the label 'ontology node' it once
%   took is gone.)
%   Text below that says "term_observation + image_observation", "1 -> 4" or  (pre-#88)
%   "the term says what the picture depicts" is history.
%
%   2026-10-29, [ngrid with no statement carried] (Jess Haley, answering
%   docs/V2_PLAN.md G26): a vintage-B document whose only edge is its
%   ontologyTableRow_id (what imageDocMaker writes when given a row) is CARRIED
%   whole as v1, needs_mapping, with a `carried_as_v1` note citing register
%   row carry-124 (did-schema 64ad58b8); it was a silent passthrough. The body is
%   unchanged either way.
%
%   2026-10-30, [vintage-B ontologyImage cases] (Jess Haley, did-schema
%   V_eta_go_forward_class_audit.md, decided 2026-10-29): (a) a vintage-B
%   document with NO non-empty edge at all (imageDocMaker makes one when given
%   no row) is carried like the row-only one, carry-124 (widened); (b) one with
%   a subject or element edge beside its ontologyTableRow_id (no NDI writer
%   makes one) is carried as malformed, carry-150. A vintage-B document with a
%   subject or element edge and NO table row is named by neither line and
%   passes through as before.
%
%   2026-12-03, [non-area image node carried] (Jess Haley, did-schema
%   did_v2_go_forward_class_audit.md): until its real values are seen, a
%   raster whose ontology node is not an anatomical area is CARRIED WHOLE AS
%   v1, `needs_mapping`, carry-197, instead of the placeholder condition with
%   the bare label variable 'ontology node' that [non-area image node,
%   revisited] built (refused once every variable binding is required). No
%   term is given to that variable, and no such variable is written.
%
%   ---------------------------------------------------------------------
%   WHY THIS MIGRATOR IS VINTAGE-AWARE, AND WHY ONE VINTAGE IS DEFERRED
%   ---------------------------------------------------------------------
%   CORRECTION, 2026-08-09 -- READ THIS BEFORE THE TWO-VINTAGE STORY BELOW.
%   This header says NDI REDEFINED `ontologyImage`, giving two did_v1 shapes.
%   That is FALSE. NDI never redefined it and VINTAGE A HAS NEVER EXISTED:
%   `git log --all --diff-filter=A -- '*ontologyImage.json'` returns exactly
%   one commit, every revision of the file carries `ontologyTableRow_id` +
%   `ontologyNode`, and searching all of NDI history for `ontologyRegion` /
%   `ontology_region` matches only DID-side alias-table commits. NDI-matlab
%   `04dcdf9` had already established this while deleting four fabricated
%   alias rows: "ontologyImage created 2025-07-03, three commits total,
%   always {ontologyNode} with an ontologyTableRow_id dependency. Never had
%   ontology_name or ontology_region."
%
%   Vintage A is DID-schema's own V_alpha/V_beta snapshot -- which the very
%   next comment block states outright ("legacy; DID-schema V_alpha/V_beta
%   ancestry") while still calling it a did_v1 vintage. Same fabrication the
%   ground-truth track exists to remove, wearing the word "legacy".
%
%   THE CODE IS LEFT EXACTLY AS IT IS, deliberately. This migrator branches
%   on SHAPE and errors when nothing matches, so a branch for a shape that
%   cannot occur simply never fires; it costs nothing and it is the safe
%   direction to be wrong in. Only the claim was wrong, and only the claim is
%   corrected. Do not plan further work around a second vintage.
%
%   The original text follows, with vintage A now understood as fabricated:
%
%   NDI REDEFINED `ontologyImage` upstream, so two incompatible shapes are
%   both "did_v1". Any migrator here has to say which one it is looking at:
%
%     VINTAGE A (legacy; DID-schema V_alpha/V_beta ancestry)
%         ontology_image.ontology_name    char  -- the CURIE
%         ontology_image.ontology_region  char  -- the human-readable label
%         depends_on: element_id                -- a subject-bearing edge
%         file:       ontology_image_file
%         superclasses: base
%
%     VINTAGE B (current NDI production; ndi_common/database_documents/
%                data/ontologyImage.json + +ndi/+setup/+NDIMaker/imageDocMaker)
%         ontology_image.ontology_nodes   char  -- a COMMA-JOINED, sorted list
%                                                 of one or more CURIEs, each
%                                                 normalised by ndi.ontology.lookup
%                                                 (the template's singular
%                                                 `ontologyNode` is STALE; the
%                                                 writer and its own lookup query
%                                                 both use the plural)
%         depends_on: ontologyTableRow_id       -- NOT a subject
%         file:       ontologyImage.ngrid
%         superclasses: base, ngrid             -- the raster rides an ngrid block
%
%   The PREVIOUS implementation read `preBody.ontology_image.region`. That
%   field exists in NEITHER vintage -- it is the *output* of the base
%   migrator (+did2/+convert/+migrators/ontology_image.m, deleted 2026-10-27), which composed
%   `region` from vintage A's two chars. But v1_to_v2 routes a class to
%   migrators_j INSTEAD OF the base (+migrators) migrator (see v1_to_v2.m, the
%   splitPackage branch), so a J migrator receives a body that has only been
%   through universalRenames -- never the base-migrator reshape. The read therefore
%   never matched a real document; it matched only the unit fixture, which had
%   been built to the base-migrator output shape. The result was silent: an empty
%   ontology_term still has fieldnames, so it satisfies `mustBeNonEmpty`, and
%   an empty depends_on edge is skipped by did2.validate.references. Every
%   ontologyImage document therefore migrated to a content-free husk that
%   passed both the quarantine gate and the orphan gate.
%
%   DISPOSITION, decided with the team (V_eta_ngrid_family_findings.md):
%
%     VINTAGE A -> MIGRATED HERE. Everything needed is on the document: the
%                  term comes from the two coordinated chars (the same idiom
%                  as +migrators_j/ontology_label.m), and `element_id` supplies
%                  the subject. 1 -> 2 (the observation + the session anchor).
%
%     VINTAGE B -> CARRIED WHOLE AS v1 (carry-124, or carry-150 when malformed;
%                  see the 2026-10-29 and 2026-10-30 notes at the top: the text
%                  below said "deferred to the NDI second pass", which the
%                  decisions replaced -- each dataset's import resolves it).
%                  The terms are resolvable here, but the SUBJECT is not: the
%                  document's only edge is `ontologyTableRow_id`, and a table
%                  row is not a subject (subject_statement.subject_id declares
%                  must_refer_to_document_class: subject). The subject is
%                  reachable only THROUGH the table row, which requires the
%                  migrated-id graph that a single-document migrator cannot
%                  see. Emitting an `observation` with value kind `term` with an empty subject_id
%                  is exactly the husk this fix exists to stop -- so we do not
%                  emit one. The document is left intact, so a dataset's import
%                  can decompose it once it names the statement.
%
%                  A passthrough MUST validate, so V_eta's `ontology_image`
%                  schema declares vintage B faithfully (ngrid superclass,
%                  ontology_nodes, ontology_table_row_id). See build_v_eta.py (deleted 2026-10-21).
%
%                  Carried with it: the raster itself (the ngrid block + the
%                  .ngrid file) and the ontologyTableRow_id provenance edge.
%                  Under R6 the natural target is an image_observation (pre-#88) beside
%                  the term observations; that is part of the ngrid work, not
%                  this fix.
%
%   #47 UPDATE, 2026-08-10 -- THE RASTER'S HOME, AND WHAT CHANGED UNDERNEATH.
%   (History. Superseded 2026-10-29: the vintage-B raster is carried whole as
%   v1, carry-124, and resolved by each dataset's import, not by a second
%   pass; see the decisions at the top.)
%   The R6 home is confirmed and it is a SECOND-PASS target, not a pass-1 one:
%   an `image_observation` (pre-#88) (+ a data_body) beside the term observations. It
%   cannot be minted here for the same reason the term observation cannot --
%   `subject_statement.subject_id` declares `must_refer_to_document_class:
%   subject`, and this document's only edge is a table row. Emitting one would
%   reproduce, exactly, the 4,563-document `image_observation.subject_id` husk  (pre-#88)
%   that the image_stack guard was just added to stop.
%
%   So the pass-1 obligation is to carry the raster INTACT, and until 2026-08-10
%   it was not being met. This migrator strips nothing -- but the SUPERCLASS
%   pass runs first (v1_to_v2.applySuperclassMigrators) and was never bypassed
%   by the migrators_j split, so +migrators/ngrid.m deleted `coordinates` and
%   `data_size` on every one of these documents before this function was
%   called. Fixed by +v1read/ngridBlock.m, which carries the v1 block
%   verbatim, plus the matching V_eta `ngrid` tombstone. `coordinates` has no
%   HOME yet (its decided destination, `axes[k].values`, belongs to #45, which
%   is blocked on #32) -- it is carried, not placed.
%
%   NOT FIXED, and it needs a human: the tombstone declares the provenance edge
%   as `ontology_table_row_id`, while NDI's template and schema both name it
%   `ontologyTableRow_id` -- and universalRenames does NOT rename depends_on
%   entry names (it skips the whole key, universalRenames.m:308; only `id` /
%   `value` -> `document_id` is rewritten). So the name a real document carries
%   is the camelCase one. It is not a quarantine (nothing validates dependency
%   names) and it is not an orphan (references.m walks the document's edges,
%   not the schema's), but the second pass has to FOLLOW this edge to reach the
%   subject, and the schema is currently describing a key no document has.
%   Two of NDI's 37 distinct `*_id` names are camelCase and both are in this
%   family (`ontologyTableRow_id`, `imageCollection_id`), so whether V_eta
%   tombstones spell NDI's edge names verbatim or snake_case them is a
%   one-off convention call, not a typo. Left as declared; raised, not decided.
%
%   THE GUARD. If the block matches neither vintage, this errors rather than
%   emitting anything. Quarantine is visible; a husk is not. In particular a
%   body presenting `region` is REJECTED BY NAME -- that shape can only come
%   from base-migrator output or from a fixture built against our own schema instead
%   of the real v1 document, which is the precise mistake being corrected here
%   (and the same mistake that hid the distance_metadata bug).
%
%   ---------------------------------------------------------------------
%   #47, 2026-08-11 -- THE RASTER FOLD, AND WHY IT CANNOT FIRE ON NDI
%   PRODUCTION DOCUMENTS TODAY. READ THIS BEFORE READING IT AS "ngrid IS DONE".
%   ---------------------------------------------------------------------
%   TEAM DECISION (jess, in session, 2026-08-11): "The ngrid documents should be
%   migrated into sampled_bodys. However, the sampled_body needs a corresponding
%   subject_statement. For ontology_image, that's most likely an
%   image_observation." That SUPERSEDES the older sign-off in  (pre-#88)
%   V_eta_image_model_plan.md, which reads "ngrid is DISSOLVED (deleted, not
%   migrated)"; the direction now confirmed is that document's own R4 section,
%   "`ngrid` -> phases into `sampled_body`".
%
%   Built below as a THIRD arm: subject + raster -> the `observation`+`term` this
%   migrator already emitted, PLUS an image_observation (pre-#88) whose value is body-
%   backed, PLUS the sampled_body carrying the grid, PLUS the shared anchor.
%   1 -> 4. The mapping itself lives in jNgridBody (shared, so the RF fold can
%   reuse it), and the sampled_body is bound to the image observation, not to the
%   term observation: the body IS the picture, and the term says what the picture
%   depicts.
%
%   THE ARM IS KEYED ON THE SUBJECT, NOT ON THE VINTAGE, because "can we name
%   who this is an observation OF" is the only question that decides whether an
%   observation may be minted at all. That is the image_stack guard restated
%   (migrators_j/image_stack.m:248) and it is the lesson of the 4,563
%   subject-less image_observations.
%
%   AND ON REAL DOCUMENTS THAT ARM DOES NOT FIRE. Stated plainly because the
%   opposite is the reassuring reading:
%
%     - The ONLY vintage that exists is B, and B's only edge is
%       `ontologyTableRow_id`. NDI's writer takes no subject at all:
%
%         $ git show origin/main:src/ndi/+ndi/+setup/+NDIMaker/imageDocMaker.m
%           createOntologyImageDoc(obj, image, ontologyNodes, options)
%             options.ontologyTableRow_id {mustBeText} = ''      <- the only edge
%           doc.set_dependency_value('ontologyTableRow_id', ...) <- the only call
%
%     - THE SUBJECT IS NOT REACHABLE THROUGH THAT EDGE EITHER, so a batch pass
%       would not rescue it. An `ontologyTableRow` never carries a subject:
%
%         $ git show origin/main:src/ndi/+ndi/+setup/+NDIMaker/tableDocMaker.m \
%               | grep -n 'set_dependency_value'
%           231:  doc = doc.set_dependency_value('document_id',value);
%
%       one call, and it is `document_id`. +migrators_j/ontology_table_row.m
%       guards on `resolvedSubject(preBody)`, which reads the SOURCE document's
%       `subject_id` dependency -- so those rows take the passthrough arm with no
%       subject to read off. image_stack.m's header records the same finding
%       independently (fact 2).
%
%     - Vintage A, the shape that DOES carry `element_id`, HAS NEVER EXISTED
%       (see the correction at the top of this file) and carries no `ngrid` block
%       even in our own fixture.
%
%   So today every real ontologyImage takes the PASSTHROUGH arm, the ngrid block
%   rides through, and `ontology_image` therefore still needs its `ngrid`
%   superclass. **RETIRING `ngrid` IS NOT UNBLOCKED BY THIS CHANGE.** What is
%   built is the fold and its guard, so that the arm exists, is tested, and is
%   the thing a future subject-minting decision switches on -- not a claim that
%   the fold has happened. The remaining options are the same three the E. coli
%   lawn plates got (mint a subject for what the image is of; resolve it in the
%   NDI second pass; accept the deferral), and they are a team call. (The team
%   decided 2026-10-29: carry it whole as v1, carry-124, for each dataset's
%   import to resolve; [ngrid with no statement carried], [vintage-B
%   ontologyImage cases].)
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (`ontologyImage`: data/ontologyImage.json + ngrid.json
%   + base.json at the locked NDI-matlab `main`, 3cb19a8, as
%   +ndi/+setup/+NDIMaker/imageDocMaker.m createOntologyImageDoc writes it: the
%   writer sets `ontologyNodes`, where the template says `ontologyNode`, and the
%   writer wins; ngrid from ndi.fun.data.mat2ngrid; the optional
%   ontologyTableRow_id; the .ngrid file). The block is read in v1's spelling
%   (`ontologyImage`, `ontologyNodes` / `ontologyNode`, and the legacy vintage's
%   fields in either spelling) or the renamed one. The superclass migrator the
%   renamed path ran, +v1read/ngridBlock.m (a guard), is called here on
%   the raw block first, so a reshaped ngrid block is still refused. A writer document (vintage B) passes through unchanged, as
%   before: the raw passthrough keeps v1's class name `ontologyImage`, under
%   which V_eta keeps no class (counted, not validated), where the renamed one
%   met the `ontology_image` class (`retire`); NDI's last step stores the v1
%   source either way, and no DID batch pass or NDI second-pass step reads the
%   class by name. What universalRenames would have discarded carries,
%   carry-100; a field, block or edge outside the template carries the
%   document, carry-100 (private/jRawAccount, jRawCarry). A legacy (vintage A)
%   document that names an ontologyTableRow_id, which the observation has no
%   place for, now carries (no register row yet) where it was dropped. A
%   carry or passthrough is the untouched v1 source.
%   did2.convert.roundtrip.ontologyImage rebuilds the v1 document;
%   testRawV1RoundTripOntologyImage compares the two.

arguments
    preBody (1,1) struct
end

src = preBody;
isRaw = isfield(preBody, 'ontologyImage');
if isRaw
    % the superclass migrator the renamed path ran first (a guard: a reshaped
    % ngrid block is refused, as before; it changes nothing)
    did2.convert.v1read.ngridBlock(src);
    % THE RAW READ (see READS RAW v1 above)
    [preBody, collision, unplaced] = jRawAccount(src, struct( ...
        'ontologyImage', {{'ontologyNode', 'ontologyNodes', 'ontologyName', 'ontology_name', ...
            'ontologyRegion', 'ontology_region'}}, ...
        'ngrid', {{'data_size', 'data_type', 'data_dim', 'coordinates'}}, ...
        'files', {{'file_list', 'file_info'}}), ...
        {'^ontologyTableRow_id$', '^element_id$', '^subject_id$'});
    if jRawCarry('ontology_image', src, collision, unplaced, 'carry-100')
        v2Body = {src};
        return;
    end
    preBody.ontology_image = preBody.ontologyImage;
    preBody = rmfield(preBody, 'ontologyImage');
end

if ~isfield(preBody, 'ontology_image') || ~isstruct(preBody.ontology_image)
    error('did2:convert:missingBlock', ...
        'ontology_image body is missing the ontology_image property block.');
end
block = preBody.ontology_image;

isVintageB = hasText(block, 'ontology_nodes') || hasText(block, 'ontology_node') ...
    || hasText(block, 'ontologyNodes') || hasText(block, 'ontologyNode');
isVintageA = hasText(block, 'ontology_name') || hasText(block, 'ontology_region') ...
    || hasText(block, 'ontologyName') || hasText(block, 'ontologyRegion');

if isVintageB
    % Carried whole as v1 (carry-124 / carry-150, below) -- the document is
    % handed on intact; each dataset's import resolves carry-124.
    % Deliberately NOT emitting an `observation` with value kind `term`: see the header. Vintage B
    % wins when both are somehow present, because its terms are authoritative.
    %
    % [ngrid with no statement carried] (Decided by Jess Haley, 2026-10-29,
    % did-schema V_eta_go_forward_class_audit.md): "an ontologyImage `ngrid`
    % whose only edge is its table row ... [is] carried whole as v1
    % `needs_mapping`". Its raster has no statement for a sampled_body to
    % belong to (a table row is not a subject; see the header), so the carry
    % is noted.
    %
    % [vintage-B ontologyImage cases] (Decided by Jess Haley, 2026-10-29):
    % "(a) a v1 `ontologyImage` with no non-empty edge at all (NDI
    % `imageDocMaker.m` makes one when given no row) is carried whole as v1
    % like the row-only case (carry-124); (b) one with a subject or element
    % edge beside its row (no NDI writer makes one) is carried as
    % `malformed`." A subject or element edge with no row is named by
    % neither line: it passes through as before.
    edges = nonEmptyEdges(preBody);
    hasRow = any(ismember(edges, {'ontologyTableRow_id', 'ontology_table_row_id'}));
    hasSubject = any(ismember(edges, {'element_id', 'subject_id'}));
    b = did2.convert.v1read.readBase(src);
    id = b.id;
    if ~ischar(id); id = ''; end
    if isempty(edges)
        % carry-register: carry-124
        did2.convert.reportNote('carried_as_v1', 'ontology_image', id, ...
            ['[carry-124] needs_mapping: ngrid (no non-empty edge, so no ' ...
            'statement for its sampled_body) ([vintage-B ontologyImage cases])']);
    elseif hasRow && hasSubject
        % carry-register: carry-150
        did2.convert.reportNote('carried_as_v1', 'ontology_image', id, ...
            ['[carry-150] malformed: a subject or element edge beside ' ...
            'ontologyTableRow_id, which no NDI writer makes ' ...
            '([vintage-B ontologyImage cases])']);
    elseif hasRow && numel(edges) == 1
        % carry-register: carry-124
        did2.convert.reportNote('carried_as_v1', 'ontology_image', id, ...
            ['[carry-124] needs_mapping: ngrid (its only edge is ontologyTableRow_id, so ' ...
            'no statement for its sampled_body) ([ngrid with no statement carried])']);
    end
    v2Body = {src};
    return;
end

if ~isVintageA
    if isfield(block, 'region')
        error('did2:convert:ontologyImageBaseMigratorShape', ...
            ['ontology_image body presents the base-migrator output shape ' ...
             '(`region`), which no did_v1 document has. A migrators_j ' ...
             'migrator receives a universalRenames-only body, so it must ' ...
             'read the did_v1 fields (`ontology_name`/`ontology_region`, or ' ...
             '`ontology_nodes`) -- not the base-migrator reshape.']);
    end
    error('did2:convert:ontologyImageUnknownShape', ...
        ['ontology_image body matches no known did_v1 vintage: expected ' ...
         '`ontology_name`/`ontology_region` (legacy) or `ontology_nodes` ' ...
         '(current NDI production). Refusing to emit an empty observation.']);
end

% --- vintage A: the term is fully resolvable on this document -----------
node = jGetCharAny(block, {'ontology_name', 'ontologyName'});
regionName = jGetCharAny(block, {'ontology_region', 'ontologyRegion'});

% did-schema #88. A document naming no subject cannot be an observation (#88
% requires the entity_id edge), so it passes through, raster and all.
subjectId = subjectOf(preBody);
if isempty(subjectId)
    v2Body = {src};
    return;
end
if isRaw && ~isempty(dependencyValue(preBody, 'ontologyTableRow_id'))
    jRawCarry('ontology_image', src, {}, {}, 'carry-100', ...
        {'depends_on(ontologyTableRow_id) (no place in the observation)'});
    v2Body = {src};
    return;
end
anchor = jSessionAnchor(preBody, 'during');
if ~(isfield(preBody, 'ngrid') && isstruct(preBody.ngrid))
    % No raster: the vintage-A term observation, unchanged. [ontology image is
    % an observation of its region] decides the RASTER's shape only.
    obs = jStatement(preBody, 'observation', subjectId, ...
        ... % NCIT:C13717 "Anatomic Site", by node: [variable terms batch 1]
        ... % (Jess Haley, 2026-11-19; 'imaged region' before)
        did2.convert.registeredTerm('NCIT:C13717', 'Anatomic Site'), jOntologyTerm(node, regionName), ...
        'ValueKind', 'term', ...
        'TimeReferenceIds', {did2.document.idOf(anchor)}, 'Id', char(did2.document.idOf(preBody)));
    v2Body = {obs, anchor};
    return;
end

% A NON-AREA NODE ON THE RASTER IS CARRIED. Decided by Jess Haley, 2026-12-03
% [non-area image node carried] (did-schema did_v2_go_forward_class_audit.md):
% "until its real values are seen, a v1 ontologyImage whose ontology node is not
% an anatomical area is carried whole as v1 and counted under carry-197
% (`needs_mapping`), instead of the placeholder condition; no term is given to
% the placeholder variable." The source goes on untouched (nothing is lost) and
% the carried_as_v1 note is the count; DETAIL names the node so the real values
% can be seen.
if ~isAnatomicalArea(node)
    % carry-register: carry-197
    did2.convert.reportNote('carried_as_v1', 'ontology_image', ...
        char(did2.document.idOf(preBody)), ...
        sprintf(['[carry-197] needs_mapping: ontology node %s is not an ' ...
        'anatomical area, so its meaning on the image is undecided ' ...
        '([non-area image node carried])'], char(node)));
    v2Body = {src};
    return;
end

% THE RASTER. Decided by Jess Haley, 2026-10-21 [ontology image is an
% observation of its region] (did-schema V_eta_spatial_transcriptomics_plan.md,
% search that marker): "a migrated v1 ontologyImage raster is one observation
% with the `intensity` value kind and variable NCIT:C221750 "Imaging Signal
% Intensity"; when its ontology node is an anatomical area, the observation's
% entity is that area's region part (per [region parts]), and any non-area node
% is a condition on the same observation. This replaces item 51's separate term
% observation for ontologyImage."
%
% So 1 -> 3: the intensity observation (it KEEPS the source id, so an inbound
% edge naming the source lands on exactly one body), its sampled_body, and the
% anchor. The ontology node (an anatomical area: any other node was carried
% above, carry-197) rides as ONE condition on that observation, variable
% NCIT:C13717 "Anatomic Site". Pass 1
%     cannot mint the region part (the part is keyed per parent, region and side
%     across the whole session, which a one-document migrator cannot see), so
%     the observation stays about the subject here and NDI's second pass
%     (ndi.migrate.internal.pathSPromotion) mints or finds the part, retargets
%     the observation onto it and drops the condition. Until that pass runs the
%     document is Bar-1 shape, not the decided final shape.
%   (History: from 2026-10-22 [non-area image node, revisited] to 2026-12-03 a
%   non-area node was a condition with the bare label variable 'ontology node'
%   and a non_area_ontology_node note; [non-area image node carried] replaced
%   that with the carry above.)
%
% The raster itself (#73 review item 51): an ordinary numeric image (NDI
% imageDocMaker.m: `image` is "a numeric matrix"), body-backed (data_body true,
% the plain array's element type on the statement's `data_type`), the bytes a
% `sampled_body` whose keys are the ngrid's dimensions (jNgridBody: data_dim ->
% one key per dimension; coordinates carried or refused, never dropped).
imgId = char(did2.document.idOf(preBody));
% Keys per #73 review item 51: a raster is keyed [y, x, (channel)]. The ngrid's
% data_dim is MATLAB's size(image) (mat2ngrid), so dimension 1 is rows (y),
% 2 columns (x), 3 the channel.
[imgBody, dataType, sourceDataType] = ...
    jNgridBody(preBody, imgId, 'migrated_ontology_image_raster', ...
    {'y', 'x', 'channel'});
% the v1 file rides as written (name and locations), as hartley_calc's bodies
% do: renaming it would cut it from the bytes NDI stores under that name
if isfield(preBody, 'files'); imgBody.files = preBody.files; end
if isfield(preBody, 'file');  imgBody.file  = preBody.file;  end
cond = did2.build.condition( ...
    did2.convert.registeredTerm('NCIT:C13717', 'Anatomic Site'), ...
    'Term', jOntologyTerm(node, regionName));
imgObs = jStatement(preBody, 'observation', subjectId, ...
    did2.convert.registeredTerm('NCIT:C221750', 'Imaging Signal Intensity'), ...
    struct(), ...
    'ValueKind', 'intensity', ...
    'DataBody', true, 'DatumType', dataType, 'SourceDatumType', sourceDataType, ...
    'Conditions', cond, ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, 'Id', imgId);
% rule `byte_order_multibyte` ([one consistency batch], Jess Haley,
% 2026-12-27): jNgridBody lists an unstated byte order of a multi-byte raster
% as a gap ([an unstated byte order is a gap], 2026-12-28); checked and counted
jByteOrderCheck(preBody, imgObs, {imgBody});
v2Body = {imgObs, imgBody, anchor};
end

function v = subjectOf(preBody)
%SUBJECTOF The subject-bearing edge, or '' when there is none.
%
%   `element_id` FIRST and `subject_id` second, matching the order every other
%   call in this file passes to jStartInteraction. `element_id` is a SUBJECT
%   edge, not a dangling non-subject one -- +migrators_j/element.m promotes
%   elements to subjects with their ids PRESERVED. That is a recurring trap in
%   this repo and it is recorded here so a reader does not re-derive it wrongly.
%
%   `ontology_table_row_id` is DELIBERATELY NOT in this list. A table row is not
%   a subject (subject_statement.subject_id declares must_refer_to_document_class
%   'subject'), and the row does not carry one either -- see the #47 block in the
%   header for the writer evidence. Accepting it here would mint observations
%   attributed to a metadata row.
v = '';
for nm = {'element_id', 'subject_id'}
    v = dependencyValue(preBody, nm{1});
    if ~isempty(v)
        return;
    end
end
end

function v = dependencyValue(preBody, name)
%DEPENDENCYVALUE The value of a named edge, '' when absent OR present-and-empty.
%
%   Three spellings are accepted because universalRenames rewrites `id`/`value`
%   to `document_id` on some paths and not others; image_stack.m's reader makes
%   the same allowance, and a copy that missed one would silently drop an edge.
v = '';
if ~isfield(preBody, 'depends_on') || ~isstruct(preBody.depends_on)
    return;
end
for k = 1:numel(preBody.depends_on)
    d = preBody.depends_on(k);
    if isfield(d, 'name') && strcmp(d.name, name)
        if isfield(d, 'value') && ~isempty(d.value)
            v = char(d.value);
        elseif isfield(d, 'document_id') && ~isempty(d.document_id)
            v = char(d.document_id);
        elseif isfield(d, 'id') && ~isempty(d.id)
            v = char(d.id);
        end
        return;
    end
end
end

% ===================== local helpers ===================================

function names = nonEmptyEdges(preBody)
%NONEMPTYEDGES The names of the document's non-empty edges (cellstr, unique).
%   A table row is `ontologyTableRow_id` (v1's spelling) or
%   `ontology_table_row_id` (a fixture's renamed one). Edges are read by
%   did2.convert.v1read.readDependsOn (a struct array or a cell of entries;
%   `value`, `id` or `document_id`). A `session_id` entry is v1's
%   base.session_id moved to an edge (v2's shape, on a body already renamed),
%   not an edge the v1 document states, so it is not counted.
names = {};
deps = did2.convert.v1read.readDependsOn(preBody);
for k = 1:numel(deps)
    if isempty(deps(k).document_id) || strcmp(char(deps(k).name), 'session_id')
        continue;
    end
    names{end+1} = char(deps(k).name); %#ok<AGROW>
end
names = unique(names);
end

function tf = isAnatomicalArea(node)
%ISANATOMICALAREA True for a UBERON CURIE ([region anatomy is UBERON], Jess
%   Haley 2026-10-21). Case-insensitive: NDI writes `uberon:` lower case.
tf = strncmpi(strtrim(char(node)), 'uberon:', 7);
end

function id = sourceId(preBody)
%SOURCEID The document's own id, for a diagnosable message. '<no base.id>' is
%   spelled out rather than left blank so an unidentifiable document reads as
%   unidentifiable instead of as an empty string someone forgot to fill.
id = '<no base.id>';
if ~isempty(did2.document.idOf(preBody))
    id = char(did2.document.idOf(preBody));
end
end

function tf = hasText(block, name)
%HASTEXT True when the block carries NAME as a non-empty char/string.
tf = false;
if ~isfield(block, name); return; end
v = block.(name);
if ischar(v)
    tf = ~isempty(v);
elseif isstring(v) && isscalar(v)
    tf = strlength(v) > 0;
end
end
