function doc = document(className, fields, options)
%DOCUMENT Build one V_eta document of CLASSNAME, checked against its schema.
%
%   DOC = did2.build.document(CLASSNAME, FIELDS, 'SessionId', SID, ...)
%   returns the document as a struct in the did2 wire shape:
%
%       document_class   {class_name, class_version, superclasses, schema_version 'V_eta'}
%       depends_on       struct array {name, document_id}
%       <block>          one property block per contributing class of the chain,
%                        in the chain's root-first order (base first)
%       files            {file_list} -- only when 'Files' is given
%
%   FLAT. The document has no class blocks: the root class's fields (`id`,
%   the creation timestamp) and every other class's fields sit at the top
%   level in one namespace, beside the envelope (document_class, depends_on,
%   files). did-schema #414; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
%   v2; layout switch is temporary], [one meaning per name, per-class
%   constraints]. The blocks above are filled class by class and merged into
%   the top level; a name two classes of the document declare is one field
%   there, given once and checked against each declaration (two different
%   values for it are refused). The builder's rules (checkRules) are checked
%   on the flat document (did-schema#569; [no nested v2 governs stored
%   documents], Jess Haley, 2026-12-15). Read a built document's id with
%   did2.document.idOf.
%
%   Everything is read from the schema that did2.schema.cache has loaded
%   (DID_SCHEMA_PATH): no field list, block layout, edge name or version is
%   written into this function.
%
%   FIELDS is a struct whose field names are the document's field names. Each
%   is routed to the block that declares it. When two blocks of the chain
%   declare the same name, pass that block as a struct instead:
%   FIELDS.(blockName) = struct(fieldName, value). Values are checked and
%   normalised field by field (see did2.build.composite for the rules on
%   nested structures), and optional fields that are not given are LEFT OUT
%   of the document rather than filled with blanks.
%
%   FREE TEXT is `notes`: did-schema did_v2_go_forward_class_audit.md [one
%   free-text field: notes] and [notes on three classes] (Jess Haley,
%   2026-10-25) renamed the `description` of `entity` and `data_body` to
%   `notes`; the old name is an undeclared field.
%
%   The root block (the root class of the chain: `base` today) is not set
%   through FIELDS. `id`, `session_id` and the creation timestamp come from
%   the options below, and the did_v1-only `base.name` is refused: V_eta
%   documents never write it (#73 item 54). The timestamp is written under
%   the name the root declares: `creation_timestamp`, or
%   `document_creation_timestamp` (did-schema [document_creation_timestamp],
%   Jess Haley, 2026-12-01), so a caller is unchanged when the schema
%   renames it.
%
%   SESSION ID: A FIELD OR AN EDGE, AS THE SCHEMA SAYS. did-schema
%   V_eta_relation_inheritance_plan.md (2026-10-20) moved `base.session_id`
%   onto a required `session_id` depends_on edge, to the session or dataset
%   entity the document is stored with (whose base.id IS its session id).
%   'SessionId' writes whichever the loaded `base` declares
%   (did2.schema.cache/sessionIdIsEdge), so a caller is unchanged on either
%   schema. On the edge shape it is the only way to give that edge: naming
%   `session_id` in 'Edges' as well is a repeated edge. On a flat schema
%   whose root declares no `session_id` (did2.schema.cache/sessionIsStated;
%   [session membership is stated, not stored]) 'SessionId' is optional and
%   writes nothing: the document's sessions come from its stated links.
%
%   Options:
%     'SessionId'          (required unless the session is stated) the
%                          session id: base.session_id, or the `session_id`
%                          edge on a schema that declares one
%     'Edges'              the depends_on edges, as either
%                            - a struct: field name = edge name, value = the
%                              document id (char), or a cellstr of ids for an
%                              edge declared `multiple` (repeated, in order), or
%                            - an N x 2 cell {name, id; name, id; ...}, or
%                            - an N x 3 cell {name, id, version; ...}: VERSION
%                              (one per id, or [] for none) is the target's
%                              version the edge pins; only an edge declared
%                              `version_link: pinned` (a provenance edge,
%                              did-schema [documents are versioned] (iv))
%                              takes one (did2:build:unpinnedEdge). When any
%                              version is given every entry carries
%                              `version` ([] where none was given: it follows
%                              the target's current version).
%                          An edge name must be declared somewhere in the chain;
%                          an instance of a numbered family `foo_#` is written
%                          `foo_1`, `foo_2`, ....
%     'Files'              cellstr of attached file names; each must be
%                          declared by the chain (a `series` file `foo` takes
%                          members `foo_0`, `foo_1`, ...).
%     'Id'                 base.id to use (e.g. an id preserved from a source
%                          document). Default: a fresh did.ido.unique_id().
%     'CreationTimestamp'  ISO-8601 UTC. Default: now. There is no sentinel.
%     'Validate'           default true: run did2.schema.cache.validateDocument
%                          on the result as the last step.
%     'SchemaCache'        a did2.schema.cache; default the shared one.
%     'ValueKind'          the value kind of a statement direction that takes
%                          one ('temperature' for an `observation`); its chain
%                          is listed after the class's own and its blocks,
%                          fields and edges are the document's too.
%     'Gaps'               struct array {field, reason}: the facts the source
%                          never stated, listed in the migration run's report
%                          (did2.convert.migrationReport 'gap') under this
%                          document's id and class. A required field (or
%                          nested field) may be left out only when a gap names
%                          its path, as the errors name it, with no block,
%                          as the flat validator names it: 'reference_point',
%                          'axes(2).positive_direction'.
%                          The document itself says nothing about it: Decided
%                          by Jess Haley, 2026-11-01 (did-schema
%                          did_v2_go_forward_class_audit.md) [migration record]
%                          (`base.needs_info` dropped) and [gap accepted when
%                          the report lists it]. With no run held, the first
%                          gap begins one.
%     'Documents'          a cell (or struct array) of documents the caller
%                          holds, and 'Database' a database to read others
%                          from (an object with get(id), e.g.
%                          did2.database.sqlitedb): where the builder looks
%                          up the documents a check beyond this one needs.
%                          Today one check reads them: an interaction that
%                          names `software_id` and a shared method
%                          (`method_id`) whose `software_id` names a
%                          different program (by name, version ignored)
%                          WARNS did2:build:softwareDiffers, never refuses
%                          (did2.build.checkSoftwareMatch; [two software
%                          links], Jess Haley, 2026-12-27). A method or
%                          software entity found in neither is not
%                          compared, silently; with neither option given
%                          nothing is looked up.
%
%   VALUE KINDS. On a schema where a direction declares `value_kind`
%   (did-schema V_eta_entity_composition_plan.md sec. 1, 2026-10-08), the
%   join leaves are gone: a temperature observation is an `observation`
%   listing `temperature`. A CLASSNAME the schema lacks of the form
%   <kind>_<direction> (a pre-composition joined name) is still read that
%   way, for old-vintage callers; new code passes the direction and
%   'ValueKind' and never writes the joined name.
%
%   Errors, all raised BEFORE any document is returned:
%     did2:build:retiredClass     CLASSNAME is listed retired by the schema's
%                                 class_disposition_meta.json (strictMode
%                                 'RetiredClasses', armed, in did2.convert too)
%     did2:build:abstractClass    CLASSNAME is abstract
%     did2:build:missingValueKind a direction that takes a value kind, given none
%     did2:build:unknownField     a name no block declares (also nested)
%     did2:build:ambiguousField   a name two blocks declare, not qualified
%     did2:build:missingField     a required field (or nested field) not given
%     did2:build:badGap           a 'Gaps' entry without a field and a reason,
%                                 or naming a field the document gives
%     did2:build:unknownEdge      an edge name the chain does not declare
%                                 (nor accepts ahead of the schema:
%                                 +build/private/pendingEdges.m)
%     did2:build:missingEdge      a required edge not given, or fewer than a
%                                 `multiple` edge's min_count
%     did2:build:repeatedEdge     several ids for an edge not declared multiple
%     did2:build:unknownFile      a file name the chain does not declare
%     did2:build:ruleViolated     a schema rule or builder check (see
%                                 +build/private/checkRules.m for the list)
%     did2:build:unknownRule      the chain declares a rule the builder cannot check
%     did2:build:typeMismatch / notScalar / notInEnum / emptyTerm / ...
%   plus any did2:validation:* from the final validateDocument.
%
%   Example:
%     v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', 'mV');
%     doc = did2.build.document('observation', ...
%         struct('variable', did2.build.term('ncit:C25613', 'Voltage'), 'value', v), ...
%         'SessionId', sessionId, 'Edges', struct('entity_id', subjectId), ...
%         'ValueKind', 'voltage');
%
%   See also did2.build.statement, did2.build.composite, did2.schema.cache.

arguments
    className (1,:) char
    fields (1,1) struct = struct()
    options.SessionId (1,:) char = ''
    options.Edges = struct()
    options.Files = {}
    options.Id (1,:) char = ''
    options.CreationTimestamp (1,:) char = ''
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.ValueKind (1,:) char = ''
    options.Gaps = struct('field', {}, 'reason', {})
    options.Documents = {}
    options.Database = []
end

cache = schemaCache(options.SchemaCache);
[className, kind] = resolveLeaf(cache, className, options.ValueKind);
% a retired class takes no new documents (Jess Haley, 2026-10-24,
% [V2 builder refuses retired]; strictMode 'RetiredClasses', armed)
checkRetired(cache, className);
classSchema = cache.getClass(className);
dc = classSchema.document_class;
if isfield(dc, 'abstract') && isequal(dc.abstract, true)
    error('did2:build:abstractClass', ...
        'Class "%s" is abstract; build one of its concrete subclasses.', className);
end
% [session membership is stated, not stored] (Decided by Jess Haley,
% 2026-11-30): on a flat schema whose root declares no `session_id`
% (did2.schema.cache/sessionIsStated) a document's sessions are stated by its
% links, so 'SessionId' is accepted and nothing is written for it; on every
% other schema it is required and written as the root declares it.
stated = cache.sessionIsStated();
if isempty(options.SessionId) && ~stated
    error('did2:build:missingField', ...
        ['''SessionId'' is required: every document belongs to a session ' ...
         '(base.session_id, or the session_id edge).']);
end
sessionEdge = cache.sessionIdIsEdge() && ~stated;

rule = cache.valueKindRule(className);
if isempty(kind) && ~isempty(rule) && ~any(strcmp(cache.superclasses(className), char(rule.root)))
    error('did2:build:missingValueKind', ...
        ['Class "%s" takes a value kind (a concrete descendant of "%s"); name it ' ...
         'with ''ValueKind'', or build "<kind>_%s".'], className, char(rule.root), className);
end
if ~isempty(kind) && isempty(rule)
    error('did2:build:missingValueKind', ...
        'Class "%s" takes no value kind, so ''ValueKind'' "%s" cannot be given.', className, kind);
end
chain = cache.documentChain(className, kind);
root = rootOf(cache, chain);   % the root class (`base` today): id, timestamp, session id
% the value cell under the name the schema gives it: `value` today, the
% kind's name once did-schema names the cell for its kind
[fields, cellName] = kindCell(cache, className, kind, chain, fields);
% an entity's type under the name the schema gives it: `type` today,
% `entity_type` once did-schema renames it
fields = entityTypeField(cache, className, chain, fields);

% ---- document_class --------------------------------------------------------
sc = did2.build.superclasses(className, 'ValueKind', kind, 'SchemaCache', cache);
doc = struct();
doc.document_class = struct( ...
    'class_name', char(dc.class_name), ...
    'class_version', char(dc.class_version), ...
    'superclasses', sc, ...
    'schema_version', did2.schema.v2Stamp());

% ---- depends_on --------------------------------------------------------------
edges = options.Edges;
if sessionEdge
    % base's own edge, after the caller's (so an edge the caller gave keeps
    % its place); a 'session_id' also given in 'Edges' is then a second id
    % for it (did2:build:repeatedEdge)
    edges = [edgePairs(edges); {'session_id', options.SessionId, []}];
end
doc.depends_on = buildEdges(cache, className, edges, chain);

% ---- blocks ------------------------------------------------------------------
info = cache.resolvePlacementFor(className, kind);
givenByBlock = routeFields(info, fields, className, root);
gaps = gapEntries(options.Gaps);
gapScope('-set', {gaps.field});
clearScope = onCleanup(@() gapScope('-clear'));
for k = 1:numel(info.blocksContributed)
    blockName = info.blocksContributed{k};
    if strcmp(blockName, root)
        doc.(root) = rootBlock(info, root, options, sessionEdge, className, stated);
        continue;
    end
    doc.(blockName) = fillBlock(info, blockName, givenByBlock);
end

% ---- files -------------------------------------------------------------------
if ~isempty(options.Files)
    doc.files = struct('file_list', {checkFiles(cache, className, options.Files, chain)});
end

clear clearScope
% the document is the blocks merged into its top level; the builder's rules
% read that flat document
doc = flattenBlocks(doc, info.blocksContributed);
% [gap accepted when the report lists it]: the gaps go in the run's migration
% report, under this document's id; a gap for a field the document gives says
% something false
for k = 1:numel(gaps)
    did2.convert.migrationReport('gap', did2.document.idOf(doc), className, ...
        gaps(k).field, gaps(k).reason);
end
[~, problems] = did2.schema.reportedGaps(doc);
if ~isempty(problems)
    error('did2:build:badGap', '%s.', strjoin(problems, '; '));
end

checkRules(cache, className, ruleView(doc, cellName), chain, doc);
if options.Validate
    cache.validateDocument(doc);
end
% [two software links] (Jess Haley, 2026-12-27; VH-Lab/DID-matlab#749): an
% interaction whose software and its shared method's name different programs
% is warned about, never refused; with nothing to look the method up in,
% nothing is compared
if ~isempty(options.Documents) || ~isempty(options.Database)
    softwareMatch(cache, className, doc, options.Documents, options.Database);
end
if stated && ~isempty(options.SessionId) && (did2.convert.migrationReport('inProgress') ...
        || did2.convert.sessionLedger('inPass'))
    % [session membership is stated, not stored]: the session given is not
    % written; while a migration is in progress, or a batch pass runs
    % (sessionLedger 'pass'), it is noted outside the
    % document for the migration's batch passes (did2.convert.sessionLedger,
    % read by did2.convert.sessionOf); outside one nothing is noted
    did2.convert.sessionLedger('record', did2.document.idOf(doc), char(options.SessionId));
end
end

% =============================================================================

function [fields, name] = kindCell(cache, className, kind, chain, fields)
% FIELDS with the value cell and its data-body flag under the names the
% schema gives them, and the cell's name. did-schema
% docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley:
% 2026-12-02 [a quantity cell is named for its kind] (the cell is a field
% named for the statement's value kind, `mass`, `ph`, not the role field
% `value`); 2026-12-01 [data_body flag is external]; 2026-12-03 [external is
% declared on value, not in the kind cell] (`value` declares `external`, so a
% flat document holds it at the top level beside the cell). A caller may
% name either way: FIELDS.value is written as the kind's cell when the schema
% names the cell so and no class of the chain declares `value`, and
% FIELDS.data_body as `external` when the chain declares `external` and not
% `data_body`. On a schema with today's `value` and `data_body` nothing moves.
name = cache.valueCellField(className, kind);
if ~isempty(name) && ~strcmp(name, 'value') && isfield(fields, 'value') ...
        && ~chainDeclares(cache, chain, 'value')
    if isfield(fields, name) && ~isAbsent(fields.(name))
        error('did2:build:ambiguousField', ...
            ['The value of "%s" was given both as `value` and as `%s`, the name ' ...
             'the schema gives its cell; give one.'], className, name);
    end
    fields.(name) = fields.value;
    fields = rmfield(fields, 'value');
end
if isfield(fields, 'data_body') && chainDeclares(cache, chain, 'external') ...
        && ~chainDeclares(cache, chain, 'data_body')
    if isfield(fields, 'external') && ~isAbsent(fields.external)
        error('did2:build:ambiguousField', ...
            ['The data-body flag of "%s" was given both as `data_body` and as ' ...
             '`external`, the name the schema gives it; give one.'], className);
    end
    fields.external = fields.data_body;
    fields = rmfield(fields, 'data_body');
end
end

function fields = entityTypeField(cache, className, chain, fields)
% FIELDS with an entity's type under the name the schema gives it. did-schema
% docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
% 2026-12-01 [timestamps, entity_type and text_kind]: entity.type ->
% entity_type ("NDI and DID code first"), so that in a flat document the
% field names what it is. A caller may name either way: FIELDS.type is
% written as `entity_type` when the chain declares `entity_type` and not
% `type` (as kindCell does for `data_body` and `external`). On a schema that
% declares `type` nothing moves.
if isfield(fields, 'type') && chainDeclares(cache, chain, 'entity_type') ...
        && ~chainDeclares(cache, chain, 'type')
    if isfield(fields, 'entity_type') && ~isAbsent(fields.entity_type)
        error('did2:build:ambiguousField', ...
            ['The type of "%s" was given both as `type` and as ' ...
             '`entity_type`, the name the schema gives it; give one.'], className);
    end
    fields.entity_type = fields.type;
    fields = rmfield(fields, 'type');
end
if isfield(fields, 'entity') && isstruct(fields.entity) && isscalar(fields.entity) ...
        && isfield(fields.entity, 'type') && chainDeclares(cache, chain, 'entity_type') ...
        && ~chainDeclares(cache, chain, 'type')
    % the block form, FIELDS.entity.type
    if isfield(fields.entity, 'entity_type') && ~isAbsent(fields.entity.entity_type)
        error('did2:build:ambiguousField', ...
            ['The type of "%s" was given both as `type` and as ' ...
             '`entity_type`, the name the schema gives it; give one.'], className);
    end
    fields.entity.entity_type = fields.entity.type;
    fields.entity = rmfield(fields.entity, 'type');
end
end

function tf = chainDeclares(cache, chain, fieldName)
% does any class of CHAIN declare a field FIELDNAME itself
tf = false;
for k = 1:numel(chain)
    own = cache.ownFields(chain{k});
    for j = 1:numel(own)
        if isstruct(own{j}) && isfield(own{j}, 'name') && strcmp(char(own{j}.name), fieldName)
            tf = true;
            return;
        end
    end
end
end

function v = ruleView(doc, name)
% The flat document as the builder's rules (checkRules) read it: the value
% cell NAME as `value`, and the data-body flag `external` as `data_body`. On
% a schema with today's names DOC is returned as it is.
v = doc;
if isfield(v, 'external') && ~isfield(v, 'data_body')
    v.data_body = v.external;
    v = rmfield(v, 'external');
end
if isempty(name) || strcmp(name, 'value') || ~isfield(v, name) || isfield(v, 'value')
    return;
end
v.value = v.(name);
v = rmfield(v, name);
end

function givenByBlock = routeFields(info, fields, className, root)
% Map each given field onto the block that declares it. A
% name two blocks declare is one field ([one meaning per name, per-class
% constraints]): it goes to each of them, and flattenBlocks keeps the one
% value.
blockNames = info.blocksContributed;
owner = containers.Map();          % field name -> cellstr of blocks
for b = 1:numel(blockNames)
    if strcmp(blockNames{b}, root) || ~isKey(info.fieldsByBlock, blockNames{b})
        continue;
    end
    entries = info.fieldsByBlock(blockNames{b});
    for f = 1:numel(entries)
        name = char(entries(f).fieldDef.name);
        if isKey(owner, name)
            owner(name) = [owner(name), blockNames(b)];
        else
            owner(name) = blockNames(b);
        end
    end
end

givenByBlock = containers.Map();
names = fieldnames(fields);
for k = 1:numel(names)
    name = names{k};
    value = fields.(name);
    if strcmp(name, 'base') || strcmp(name, root)
        error('did2:build:unknownField', ...
            ['The %s block is set through the ''SessionId'', ''Id'' and ' ...
             '''CreationTimestamp'' options, not through FIELDS.'], root);
    elseif isKey(owner, name)
        blocks = owner(name);
        for b = 1:numel(blocks)
            givenByBlock = put(givenByBlock, blocks{b}, name, value);
        end
    elseif any(strcmp(name, blockNames)) && isstruct(value) && isscalar(value)
        inner = fieldnames(value);
        for j = 1:numel(inner)
            if ~isKey(owner, inner{j}) || ~any(strcmp(owner(inner{j}), name))
                error('did2:build:unknownField', ...
                    'Block "%s" of "%s" declares no field "%s".', name, className, inner{j});
            end
            givenByBlock = put(givenByBlock, name, inner{j}, value.(inner{j}));
        end
    else
        declared = sort(keys(owner));
        error('did2:build:unknownField', ...
            'Class "%s" declares no field "%s". Declared (outside base): %s.', ...
            className, name, strjoin(declared, ', '));
    end
end
end

function m = put(m, blockName, fieldName, value)
if isKey(m, blockName)
    s = m(blockName);
else
    s = struct();
end
if isfield(s, fieldName)
    error('did2:build:ambiguousField', ...
        'Field "%s.%s" was given twice.', blockName, fieldName);
end
s.(fieldName) = value;
m(blockName) = s;
end

function block = fillBlock(info, blockName, givenByBlock)
block = struct();
if isKey(givenByBlock, blockName)
    given = givenByBlock(blockName);
else
    given = struct();
end
if ~isKey(info.fieldsByBlock, blockName)
    return;
end
entries = info.fieldsByBlock(blockName);
for f = 1:numel(entries)
    def = entries(f).fieldDef;
    name = char(def.name);
    path = name;   % a flat document's field is named without a block
    if isfield(given, name) && ~isAbsent(given.(name))
        block.(name) = fillField(def, given.(name), path);
    elseif isfield(def, 'mustBeNonEmpty') && logical(def.mustBeNonEmpty) ...
            && ~gapScope('-has', path)
        error('did2:build:missingField', 'Required field "%s" was not given.', path);
    end
end
end

function root = rootOf(cache, chain)
% The chain's root class: the one with no superclass (`base` today,
% `document` after the switch). Not chain{1}: a class with two parents
% (clock_alignment: data and relation) lists a parent before the root.
for k = 1:numel(chain)
    if isempty(cache.superclasses(chain{k}))
        root = chain{k};
        return;
    end
end
error('did2:build:badSchema', ...
    'No class in the chain (%s) is a root (a class with no superclass).', ...
    strjoin(chain, ', '));
end

function blk = rootBlock(info, root, options, sessionEdge, className, stated)
% The root class's block: the id, the creation timestamp under the name the
% root declares (creation_timestamp, or document_creation_timestamp), and
% the session id when the root declares it as a field.
id = options.Id;
if isempty(id)
    % random outside a migration; inside one, derived from the v1 source and
    % the class (did2.convert.mintId, practice (b) of [migration reliability
    % practices], Jess Haley, 2026-10-26)
    id = did2.convert.mintId(['build:' className]);
end
ts = options.CreationTimestamp;
if isempty(ts)
    dt = datetime('now', 'TimeZone', 'UTC');
    dt.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''';
    ts = char(string(dt));
end
stamps = {'creation_timestamp', 'document_creation_timestamp'};
% `version`: a built document is version 1 ([documents are versioned], Jess
% Haley, 2026-12-18; did-schema): written when the root declares it, as the
% other root fields are; only the database writes a later version
supplied = struct('id', id, 'session_id', options.SessionId, ...
    stamps{1}, ts, stamps{2}, ts, 'version', 1);
need = {'id', 'session_id'};
if sessionEdge || stated
    % written as the root's edge instead, or (stated) not written at all
    supplied = rmfield(supplied, 'session_id');
    need = {'id'};
end
blk = struct();
entries = struct('fieldDef', {});
if isKey(info.fieldsByBlock, root)
    entries = info.fieldsByBlock(root);
end
for f = 1:numel(entries)
    name = char(entries(f).fieldDef.name);
    if isfield(supplied, name)
        blk.(name) = supplied.(name);
    end
end
missing = reshape(setdiff(need, fieldnames(blk)), 1, []);
if ~any(isfield(blk, stamps))
    missing{end+1} = strjoin(stamps, ' or ');
end
if ~isempty(missing)
    error('did2:build:badSchema', ...
        ['The loaded root class "%s" does not declare %s. did2.build targets ' ...
         'V_eta (base.creation_timestamp, renamed from datestamp 2026-08-13); ' ...
         'check DID_SCHEMA_PATH.'], root, strjoin(missing, ', '));
end
end

function flat = flattenBlocks(doc, blockNames)
% The flat document: the envelope, then every block's fields at the top
% level, root first, in the chain's order; then files. A name two blocks
% hold is one field: the same value, or did2:build:ambiguousField.
flat = struct();
flat.document_class = doc.document_class;
flat.depends_on = doc.depends_on;
from = struct();
for b = 1:numel(blockNames)
    name = blockNames{b};
    if ~isfield(doc, name)
        continue;
    end
    blk = doc.(name);
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        fn = fns{j};
        if any(strcmp(fn, {'document_class', 'depends_on', 'file', 'files'}))
            error('did2:build:ambiguousField', ...
                ['Field "%s" of block "%s" is named like an envelope key; a flat ' ...
                 'document cannot hold it.'], fn, name);
        end
        if isfield(flat, fn)
            if ~isequal(flat.(fn), blk.(fn))
                error('did2:build:ambiguousField', ...
                    ['Field "%s" is declared by blocks %s and %s with different ' ...
                     'values; a flat document holds one.'], fn, from.(fn), name);
            end
            continue;
        end
        flat.(fn) = blk.(fn);
        from.(fn) = name;
    end
end
if isfield(doc, 'files')
    flat.files = doc.files;
end
end

function entries = gapEntries(given)
% The 'Gaps' option as {field, reason} entries, each with both.
entries = struct('field', {}, 'reason', {});
if isempty(given)
    return;
end
if ~isstruct(given) || ~all(isfield(given, {'field', 'reason'}))
    error('did2:build:badGap', ...
        '''Gaps'' is a struct array with fields field and reason.');
end
for k = 1:numel(given)
    f = strtrim(char(given(k).field));
    r = strtrim(char(given(k).reason));
    if isempty(f) || isempty(r)
        error('did2:build:badGap', ...
            '''Gaps''(%d) needs both a field and a reason.', k);
    end
    entries(end+1) = struct('field', f, 'reason', r); %#ok<AGROW>
end
end

function edges = buildEdges(cache, className, given, chain)
% Check the given edges against every depends_on the chain declares.
arguments
    cache (1,1) did2.schema.cache
    className {mustBeText}
    given % a struct or name/value cell; edgePairs checks the shape
    chain {mustBeA(chain, 'cell')}
end

declared = containers.Map();
order = {};
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'depends_on')
        continue;
    end
    deps = asDefs(s.depends_on);
    for d = 1:numel(deps)
        name = char(deps{d}.name);
        declared(name) = deps{d};
        order{end+1} = name; %#ok<AGROW>
    end
end
% Edges did2.build accepts before did-schema declares them (the siblings-first
% order: the builder accepts a new edge, then a class declares it). Used only
% while the chain declares no edge of that name; see +build/private/pendingEdges.m.
pending = pendingEdges();
for p = 1:numel(pending)
    name = pending(p).def.name;
    if any(strcmp(chain, pending(p).on)) && ~isKey(declared, name)
        declared(name) = pending(p).def;
        order{end+1} = name; %#ok<AGROW>
    end
end

pairs = edgePairs(given);
edges = struct('name', {}, 'document_id', {});
versions = {};   % per entry: the pinned version, or [] (follows the current one)
counts = containers.Map();
for k = 1:size(pairs, 1)
    name = pairs{k, 1};
    ids = pairs{k, 2};
    pinned = pairs{k, 3};
    declName = declaredNameFor(declared, name);
    if isempty(declName)
        error('did2:build:unknownEdge', ...
            'Class "%s" declares no edge "%s". Declared: %s.', ...
            className, name, strjoin(order, ', '));
    end
    dep = declared(declName);
    if ischar(ids) || (isstring(ids) && isscalar(ids))
        ids = {char(ids)};
    elseif isstring(ids)
        ids = cellstr(ids);
    elseif ~iscellstr(ids)
        error('did2:build:typeMismatch', ...
            'Edge "%s" must be a document id (char) or a cellstr of ids.', name);
    end
    isMultiple = isfield(dep, 'multiple') && isequal(dep.multiple, true);
    prior = 0;
    if isKey(counts, name)
        prior = counts(name);
    end
    if ~isMultiple && prior + numel(ids) > 1
        error('did2:build:repeatedEdge', ...
            'Edge "%s" of "%s" is not declared `multiple` and takes one id; %d given.', ...
            name, className, prior + numel(ids));
    end
    % [documents are versioned] (iv), did-schema: a provenance edge (declared
    % `version_link: pinned`) may name the version of its target it used
    if ~isempty(pinned)
        if ~(isfield(dep, 'version_link') && strcmp(char(dep.version_link), 'pinned'))
            error('did2:build:unpinnedEdge', ...
                ['Edge "%s" of "%s" follows its target''s current version; only an ' ...
                 'edge declared `version_link: pinned` takes a version.'], name, className);
        end
        if ~isnumeric(pinned) || numel(pinned) ~= numel(ids) || any(pinned < 1) ...
                || any(pinned ~= round(pinned))
            error('did2:build:typeMismatch', ...
                'Edge "%s": give one positive integer version per id (%d id(s)).', name, numel(ids));
        end
    end
    for j = 1:numel(ids)
        if isempty(strtrim(ids{j}))
            error('did2:build:missingEdge', ...
                'Edge "%s" was given an empty id; leave an optional edge out instead.', name);
        end
        edges(end+1) = struct('name', name, 'document_id', ids{j}); %#ok<AGROW>
        if isempty(pinned)
            versions{end+1} = []; %#ok<AGROW>
        else
            versions{end+1} = double(pinned(j)); %#ok<AGROW>
        end
    end
    counts(name) = prior + numel(ids);
end
if any(~cellfun(@isempty, versions))
    % only when a version is given, so a document without one is unchanged
    [edges.version] = versions{:};
end

for k = 1:numel(order)
    dep = declared(order{k});
    name = order{k};
    n = 0;
    if isKey(counts, name)
        n = counts(name);
    end
    if endsWith(name, '_#')
        continue;   % a numbered family: its count is not an edge's to require
    end
    required = isfield(dep, 'mustBeNonEmpty') && isequal(dep.mustBeNonEmpty, true);
    if required && n == 0
        error('did2:build:missingEdge', 'Class "%s" requires edge "%s".', className, name);
    end
    if isfield(dep, 'min_count') && ~isempty(dep.min_count) && n > 0 && n < dep.min_count
        error('did2:build:missingEdge', ...
            'Edge "%s" of "%s" needs at least %d ids when given; %d given.', ...
            name, className, dep.min_count, n);
    end
    if isfield(dep, 'min_count') && ~isempty(dep.min_count) && dep.min_count > 0 && n == 0
        error('did2:build:missingEdge', ...
            'Edge "%s" of "%s" needs at least %d ids; none given.', name, className, dep.min_count);
    end
end
end

function pairs = edgePairs(given)
% {name, ids, versions} rows; versions [] unless an N x 3 cell gives them
if isstruct(given)
    if ~isscalar(given)
        error('did2:build:typeMismatch', '''Edges'' must be a scalar struct or an N x 2 (or N x 3) cell.');
    end
    names = fieldnames(given);
    pairs = cell(numel(names), 3);
    for k = 1:numel(names)
        pairs{k, 1} = names{k};
        pairs{k, 2} = given.(names{k});
    end
elseif iscell(given) && (isempty(given) || size(given, 2) == 2 || size(given, 2) == 3)
    pairs = given;
    if isempty(pairs)
        pairs = cell(0, 3);
    elseif size(pairs, 2) == 2
        pairs(:, 3) = {[]};
    end
    for k = 1:size(pairs, 1)
        pairs{k, 1} = char(pairs{k, 1});
    end
else
    error('did2:build:typeMismatch', '''Edges'' must be a scalar struct or an N x 2 (or N x 3) cell.');
end
end

function declName = declaredNameFor(declared, name)
declName = '';
if isKey(declared, name)
    declName = name;
    return;
end
tok = regexp(name, '^(.*)_\d+$', 'tokens', 'once');
if ~isempty(tok) && isKey(declared, [tok{1} '_#'])
    declName = [tok{1} '_#'];
end
end

function list = checkFiles(cache, className, files, chain)
arguments
    cache (1,1) did2.schema.cache
    className {mustBeText}
    files % char, string or cellstr; checked below
    chain {mustBeA(chain, 'cell')}
end

if ischar(files) || isstring(files)
    files = cellstr(files);
end
if ~iscellstr(files)
    error('did2:build:typeMismatch', '''Files'' must be a cellstr of file names.');
end
names = {};
series = false(1, 0);
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'file')
        continue;
    end
    decl = asDefs(s.file);
    for d = 1:numel(decl)
        names{end+1} = char(decl{d}.name); %#ok<AGROW>
        series(end+1) = isfield(decl{d}, 'series') && isequal(decl{d}.series, true); %#ok<AGROW>
    end
end
for k = 1:numel(files)
    f = files{k};
    ok = any(strcmp(f, names(~series)));
    for j = find(series)
        ok = ok || ~isempty(regexp(f, ['^' regexptranslate('escape', names{j}) '_\d+$'], 'once'));
    end
    if ~ok
        error('did2:build:unknownFile', ...
            'Class "%s" declares no file "%s". Declared: %s.', ...
            className, f, strjoin(names, ', '));
    end
end
list = reshape(files, 1, []);
end
