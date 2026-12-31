classdef cache < handle
    % did2.schema.cache  v2 schema cache.
    %
    %   Loads v2 schema files lazily, resolves superclass chains,
    %   builds blank documents in the v2 class-scoped wire shape,
    %   and validates documents against their class definitions.
    %
    %   Document shape (v2 "JSON Format: Document Instances"):
    %     document_class
    %       .class_name       string         concrete class
    %       .class_version    string         semver of the concrete class
    %       .superclasses     array          [{class_name, class_version}]
    %     depends_on          array          [{name, value}]
    %     <class_name>        object         one property block per class
    %                                        in the chain. Contains the
    %                                        field values that class
    %                                        declared (empty {} if it
    %                                        declares no fields).
    %
    %   MATLAB representation: every key in the v2 wire shape is a
    %   valid MATLAB struct field name (no leading underscores anywhere
    %   after the v2 SPEC's "drop underscore prefixes" update), so
    %   the in-memory representation is the JSON shape verbatim.
    %   `jsondecode` returns a struct with the same field names, and
    %   `jsonencode` writes them back without any rename pass.
    %
    %   did2.schema.cache Properties:
    %       schemaPath      - filesystem path to a v2 schema dir.
    %       loadedClasses   - containers.Map of classname -> raw schema.
    %       curieRegistry   - parsed CURIE_lookups_meta.json contents.
    %
    %   ENFORCEMENT SWITCHES (open items #32, #37 and #38)
    %   -------------------------------------------------
    %   Three rules the schema DECLARES were, until this change, read by
    %   nothing. Two are about non-emptiness:
    %
    %     #37  `mustBeNonEmpty` on a `depends_on` entry. validateDocument
    %          never looked at `depends_on` at all -- the only mentions of
    %          the key in this file were a comment, buildBlankDocument's
    %          empty seed, and the allowed-top-level-keys list. The other
    %          half of the story is did2.validate.references, which skips
    %          empty edges; that skip is CORRECT for what references does
    %          (an edge with no id cannot dangle, and references is handed
    %          no schema so it cannot know which edges are required). The
    %          missing check belongs here, where the schema is visible.
    %
    %     #38  An ALL-BLANK COMPOSITE. isEmptyValue calls a struct empty
    %          only when it has NO FIELDNAMES, so an ontology_term of
    %          {node:'', name:''} satisfies mustBeNonEmpty while saying
    %          nothing. isVacuousValue is the recursive all-leaves-blank
    %          test that catches it.
    %
    %   and the third is about vocabulary:
    %
    %     #32  `constraints.binding` (T8). validateConstraints handled
    %          five keywords -- maxLength, minLength, minimum, maximum,
    %          enum -- and dropped every other key into `otherwise`, so a
    %          binding was a comment with JSON syntax. checkBinding reads
    %          the two things a binding can state with no ontology loaded:
    %          an inline `values` set, and `node_form: curie`. Ontology
    %          MEMBERSHIP is still out of scope (NDIC.txt lives in
    %          VH-Lab/ndi-ontology-matlab).
    %
    %   ALL THREE ARE ARMED BY DEFAULT. The authority for the defaults is
    %   `strictMode` below, and it is where the reasoning lives:
    %
    %     #38 NonVacuousFields      ARMED  -- 0 measured cost
    %     #37 RequiredDependencies  ARMED  -- 7,233 measured cost, ON PURPOSE
    %     #32 BindingConformance    ARMED  -- 0 measured cost (2026-12)
    %
    %   #32 was armed under two decisions of Jess Haley, 2026-12-03
    %   (did-schema did_v2_go_forward_class_audit.md): [binding check armed
    %   after a corpus count] ("if it refuses nothing, it is armed by
    %   default") and [nested check lands before arming] step (4) (armed
    %   once every name-only variable writers emit has a registered term).
    %   Measured armed: 0 quarantined on every DID corpus (DID-matlab#601,
    %   94ecf18e), and NDI-matlab V2 green with it armed (see strictMode).
    %   Tracked in Waltham-Data-Science/did-schema#89. It reaches nested
    %   bound fields too (validateNestedBindings).
    %
    %   THE TWO ARMED ONES WERE ARMED ON OPPOSITE EVIDENCE, and that
    %   distinction must not be flattened back out. #38 costs nothing
    %   measured. #37 is armed
    %   AGAINST its measurement -- the same corpus run reports 7,233 empty
    %   required edges, so the corpus gates are EXPECTED TO GO RED. The
    %   team's instruction was "arm it, we want to see issues so we can fix
    %   them": a loud red gate beats a hollow document that validates while
    %   naming nobody.
    %
    %   The earlier rule here -- "enforcement is gated on the census
    %   reaching zero" -- is therefore SUPERSEDED for #37 by an explicit
    %   decision to enforce first and repair against the noise. The census
    %   (did2.validate.silentLoss) still measures both conditions and still
    %   raises nothing; its job is now to PREDICT the gate rather than to
    %   permit it, which is why the two implementations of each rule are
    %   locked together by test. See
    %   did-schema/schemas/V_eta_ground_truth_plan.md Phase 1.
    %
    %   Set them per-process with did2.schema.cache.strictMode, or per-CI-
    %   job with the environment variables DID_ENFORCE_REQUIRED_DEPENDENCIES,
    %   DID_ENFORCE_NONVACUOUS_FIELDS and DID_ENFORCE_BINDING_CONFORMANCE.
    %   All three are armed, so an explicit 0/false/no/off DISARMS one; an
    %   unset or misspelled value leaves it armed.
    %
    %   did2.schema.cache Static Methods:
    %       shared          - return the process-wide singleton cache.
    %       setSchemaPath   - rebuild the singleton at a new schema path.
    %       resetSingleton  - drop the cached singleton (test helper).
    %       strictMode      - read/set the #32, #37 and #38 enforcement
    %                         switches.
    %       sessionIdOf     - a body's session id: the base.session_id field,
    %                         else the session_id edge.
    %
    %   did2.schema.cache Methods:
    %       getClass            - resolved class definition for a name.
    %       sessionIdIsEdge     - does `base` declare session_id as an edge
    %                             (did-schema, 2026-10-20) or as the field?
    %       sourceUnitIsTerm    - is a value's `source_unit` an ontology_term
    %                             (did-schema, 2026-10-21) or char?
    %       datumOrderBlock     - which block declares `datum_order`:
    %                             `data` (did-schema #88, 2026-10-20) or
    %                             `sampled_body`?
    %       requiredDependencies - depends_on names declared mustBeNonEmpty
    %                             anywhere in a class chain (#37).
    %       unpopulatedRequiredDependencies - which of those a given body
    %                             leaves absent or blank (#37).
    %   (isVacuousValue, the #38 predicate, is PRIVATE -- it is reached
    %    through validateDocument, and did2.validate.silentLoss carries the
    %    report-only twin of the same rule.)
    %       superclasses        - ancestor chain (parent first, root last).
    %       classChain          - root-first list including the class itself.
    %       ownFields           - the `fields` list a class declares directly.
    %       fieldsFor           - merged inherited fields tagged with the
    %                             declaring class (struct array).
    %       resolvePlacement    - per-block field layout for a concrete class,
    %                             honoring per-field `placement`.
    %       loadAllSchemas      - parse every *.json in the schema dir.
    %       queryablePaths      - scalar and array-iteration paths
    %                             declared by the loaded schemas.
    %       buildBlankDocument  - blank v2 document in the wire shape.
    %       validateDocument    - validate a did2.document instance.
    %
    %   See also: did2.document.

    properties (SetAccess = private)
        schemaPath (1,:) char = ''
        loadedClasses
        curieRegistry struct = struct()
        termRegistry struct = struct()
        bindingRegistry struct = struct()
        % class_disposition_meta.json, parsed (did2.schema.retiredIndex);
        % empty struct when the schema has no such file
        classDisposition struct = struct()
    end

    properties (Access = private)
        % Per-class results of superclasses() and resolvePlacement(),
        % computed once per class for the life of this instance. Both are
        % pure functions of the loaded schemas, which only ever grow here
        % (getClass caches every file it reads; a new schema path makes a
        % new instance), so a remembered answer cannot go stale. Every
        % document read used to recompute them: listing the 10,536 Haley v2
        % subjects called getClass 900,580 times.
        superclassMemo
        placementMemo
        % Per (class, declared superclasses): what rehydrate coerces (the
        % blocks and their field definitions). Pure in the loaded schemas.
        rehydrateMemo
        % Per class (and value kind): where the class declares a `matrix`
        % field (matrixFieldPaths). Pure in the loaded schemas, as above.
        matrixPathMemo
        % Per field type name: does it name a value class (namesValueClass)?
        % Pure in the loaded schemas, as above.
        valueClassMemo
        % Per (class, value kind): the field holding the value cell
        % (valueCellField). Pure in the loaded schemas, as above.
        cellFieldMemo
        % Class name -> its schema file, found recursively under schemaPath
        % (did2.schema.cache.classFilesIn; [schema folders by family]).
        classFiles
    end

    methods (Access = private)
        function obj = cache(schemaPath)
            % Private constructor — use did2.schema.cache.shared().
            arguments
                schemaPath (1,:) char = did2.schema.cache.defaultSchemaPath()
            end
            obj.schemaPath = schemaPath;
            obj.loadedClasses = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.superclassMemo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.placementMemo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.rehydrateMemo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.matrixPathMemo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.valueClassMemo = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            obj.cellFieldMemo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.classFiles = did2.schema.cache.classFilesIn(schemaPath);
            obj.loadRegistry();
        end
    end

    methods
        function s = getClass(obj, className)
            % getClass - return the parsed schema struct for className.
            arguments
                obj
                className (1,:) char
            end
            if obj.loadedClasses.isKey(className)
                s = obj.loadedClasses(className);
                return;
            end
            schemaFile = obj.classFile(className);
            if ~isfile(schemaFile)
                error('did2:schema:missingClass', ...
                    'No schema file for class "%s" at %s.', className, schemaFile);
            end
            s = jsondecode(fileread(schemaFile));
            obj.loadedClasses(className) = s;
            % [quantity reference type] (Jess Haley, 2026-10-27, did-schema
            % V_eta_go_forward_class_audit.md; did-schema #66 as rescoped
            % 2026-10-21): a nested field that names a value class in its
            % `type` and declares no `fields` of its own takes that class's
            % `value` cell, expanded here so that every reader of the schema
            % (validateDocument, rehydrate, queryablePaths, did2.build) sees
            % the same shape it sees for today's hand-copied cell. A field
            % that still carries its own `fields` (the copied cells in
            % chemical, formulation, dose, ...) is left exactly as written,
            % so the schema can drop the copies after this lands. The raw
            % parse is stored FIRST, so a reference cycle reads the raw class
            % rather than recursing for ever.
            if isfield(s, 'fields') && ~isempty(s.fields)
                [expanded, changed] = obj.expandValueReferences(s.fields, className);
                if changed
                    s.fields = expanded;
                    obj.loadedClasses(className) = s;
                end
            end
            % A value kind's own cell, named for the kind ([a quantity cell
            % is named for its kind], Jess Haley, 2026-12-02), is the
            % statement's cell and holds a series, as `value` did: its slots
            % are marked `kind_cell_slot` for did2.schema.numericShapeFields.
            % A copy embedded elsewhere (a dose's `mass`) is not
            % (valueCellDef drops the mark).
            [tagged, changed] = did2.schema.cache.markKindCell(s, className);
            if changed
                s = tagged;
                obj.loadedClasses(className) = s;
            end
        end

        function tf = namesValueClass(obj, typeName)
            % namesValueClass - true when TYPENAME, a field's `type`, names a
            %   value class: a class in this schema whose ancestors include
            %   `value` ([quantity reference type], Jess Haley, 2026-10-27:
            %   "all value classes, including count, score, gain, ph"). A
            %   primitive type (char, double, structure, ontology_term, ...)
            %   never does, even where a class of that name exists.
            arguments
                obj
                typeName (1,:) char
            end
            if isKey(obj.valueClassMemo, typeName)
                tf = obj.valueClassMemo(typeName);
                return;
            end
            tf = false;
            primitive = {'did_uid', 'char', 'string', 'integer', 'double', ...
                'matrix', 'timestamp', 'boolean', 'structure', 'ontology_term', ...
                'number_or_text'};
            if ~isempty(typeName) && ~any(strcmp(typeName, primitive)) ...
                    && ~strcmp(typeName, 'value') && obj.hasClass(typeName)
                tf = any(strcmp(obj.superclasses(typeName), 'value'));
            end
            obj.valueClassMemo(typeName) = tf;
        end

        function names = superclasses(obj, className)
            % superclasses - transitive ancestor list across multiple
            %   inheritance. BFS over every parent class_name in each
            %   ancestor's `document_class.superclasses` array, deduped
            %   by class name. Order: direct parents first (in their
            %   schema-declared order), then grandparents, etc.
            %
            %   For single-inheritance schemas the order matches the
            %   leaf-first convention used before the multi-parent fix
            %   (e.g., 'demoB' -> {'demoA', 'base'}); multi-parent
            %   classes flatten their ancestor DAG in BFS order. The
            %   classChain() wrapper still applies fliplr to put
            %   deepest-discovered ancestors at the front and the
            %   class itself at the back.
            arguments
                obj
                className (1,:) char
            end
            if isKey(obj.superclassMemo, className)
                names = obj.superclassMemo(className);
                return;
            end
            names = {};
            visited = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            visited(className) = true;
            queue = {className};
            while ~isempty(queue)
                current = queue{1};
                queue(1) = [];
                s = obj.getClass(current);
                if ~isstruct(s) || ~isfield(s, 'document_class') ...
                        || ~isstruct(s.document_class) ...
                        || ~isfield(s.document_class, 'superclasses') ...
                        || isempty(s.document_class.superclasses)
                    continue;
                end
                sc = s.document_class.superclasses;
                for k = 1:numel(sc)
                    parent = obj.elementAt(sc, k);
                    if ~isstruct(parent) || ~isfield(parent, 'class_name')
                        continue;
                    end
                    parentName = char(parent.class_name);
                    if isempty(parentName) || visited.isKey(parentName)
                        continue;
                    end
                    visited(parentName) = true;
                    names{end+1} = parentName; %#ok<AGROW>
                    queue{end+1} = parentName; %#ok<AGROW>
                end
            end
            obj.superclassMemo(className) = names;
        end

        function chain = classChain(obj, className)
            % classChain - root-first list of class names including the
            %   class itself. For 'demoB' -> {'base', 'demoA', 'demoB'}.
            arguments
                obj
                className (1,:) char
            end
            chain = [fliplr(obj.superclasses(className)), {className}];
        end

        function rule = valueKindRule(obj, className)
            % valueKindRule - the `value_kind` composition rule CLASSNAME
            %   declares or inherits, or [] when none does.
            %
            %   A statement direction (observation, assertion, ...) declares
            %   `document_class.value_kind = {root, count}`: a document of it
            %   lists, after its own chain, the chain of `count` concrete
            %   descendants of `root` (its value kind). did-schema
            %   V_eta_entity_composition_plan.md sec. 1 (2026-10-08, a
            %   proposal built ahead of signature).
            arguments
                obj
                className (1,:) char
            end
            rule = [];
            chain = obj.classChain(className);
            for k = numel(chain):-1:1
                s = obj.getClass(chain{k});
                if isstruct(s) && isfield(s, 'document_class') ...
                        && isfield(s.document_class, 'value_kind') ...
                        && ~isempty(s.document_class.value_kind)
                    rule = s.document_class.value_kind;
                    return;
                end
            end
        end

        function kind = documentValueKind(obj, className, declaredAncestors)
            % documentValueKind - the value kind a document of CLASSNAME
            %   names in its superclasses, or '' when its class takes none.
            %
            %   A class takes a kind when it carries a `value_kind` rule and
            %   its own chain does not already hold a descendant of the
            %   rule's root (a named calculator such as
            %   tuning_curve_calculation does). The kind is the first name
            %   after the class's own ancestors in DECLAREDANCESTORS.
            %   Raises did2:validation:missingValueKind when a kind is
            %   needed and none is listed, and did2:validation:badValueKind
            %   when the listed name is not a concrete descendant of root.
            arguments
                obj
                className (1,:) char
                declaredAncestors cell
            end
            kind = '';
            rule = obj.valueKindRule(className);
            if isempty(rule)
                return;
            end
            root = char(rule.root);
            own = obj.superclasses(className);
            if any(strcmp(own, root))
                return;
            end
            if numel(declaredAncestors) <= numel(own)
                error('did2:validation:missingValueKind', ...
                    ['Class "%s" takes exactly one value kind (a concrete ' ...
                     'descendant of "%s") in its superclasses, after its own ' ...
                     'chain {%s}; the document lists none.'], ...
                    className, root, strjoin(own, ', '));
            end
            kind = char(declaredAncestors{numel(own) + 1});
            if ~obj.hasClass(kind) || ~any(strcmp(obj.superclasses(kind), root))
                error('did2:validation:badValueKind', ...
                    '"%s" is not a value kind: it does not descend from "%s".', ...
                    kind, root);
            end
            ks = obj.getClass(kind);
            if isfield(ks.document_class, 'abstract') && isequal(ks.document_class.abstract, true)
                error('did2:validation:badValueKind', ...
                    'Value kind "%s" is abstract; name a concrete one.', kind);
            end
        end

        function names = documentAncestors(obj, className, kind)
            % documentAncestors - the superclasses a document of CLASSNAME
            %   with value kind KIND lists: the class's own, then KIND and
            %   its ancestors that the class's chain does not already hold.
            %   KIND '' gives superclasses(CLASSNAME).
            arguments
                obj
                className (1,:) char
                kind (1,:) char = ''
            end
            names = obj.superclasses(className);
            if isempty(kind)
                return;
            end
            extra = [{kind}, obj.superclasses(kind)];
            for j = 1:numel(extra)
                if ~any(strcmp(names, extra{j}))
                    names{end+1} = extra{j}; %#ok<AGROW>
                end
            end
        end

        function chain = documentChain(obj, className, kind)
            % documentChain - root-first chain of a document of CLASSNAME
            %   with value kind KIND: classChain(CLASSNAME), then the kind's
            %   own chain without the classes already in it.
            arguments
                obj
                className (1,:) char
                kind (1,:) char = ''
            end
            chain = obj.classChain(className);
            if isempty(kind)
                return;
            end
            extra = obj.classChain(kind);
            for j = 1:numel(extra)
                if ~any(strcmp(chain, extra{j}))
                    chain{end+1} = extra{j}; %#ok<AGROW>
                end
            end
        end

        function info = resolvePlacementFor(obj, className, kind)
            % resolvePlacementFor - resolvePlacement(CLASSNAME), plus the
            %   blocks and fields of value kind KIND when one is named. The
            %   two memoised maps are COPIED, never modified.
            arguments
                obj
                className (1,:) char
                kind (1,:) char = ''
            end
            info = obj.resolvePlacement(className);
            if isempty(kind)
                return;
            end
            ik = obj.resolvePlacement(kind);
            merged = containers.Map('KeyType', 'char', 'ValueType', 'any');
            sources = {info.fieldsByBlock, ik.fieldsByBlock};
            for m = 1:numel(sources)
                src = sources{m};
                ks = keys(src);
                for j = 1:numel(ks)
                    if ~isKey(merged, ks{j})
                        merged(ks{j}) = src(ks{j});
                    end
                end
            end
            blocks = info.blocksContributed;
            for j = 1:numel(ik.blocksContributed)
                if ~any(strcmp(blocks, ik.blocksContributed{j}))
                    blocks{end+1} = ik.blocksContributed{j}; %#ok<AGROW>
                end
            end
            info.blocksContributed = blocks;
            info.fieldsByBlock = merged;
            info.chain = obj.documentChain(className, kind);
        end

        function s = rehydrate(obj, s)
            % rehydrate - restore MATLAB shapes JSON cannot carry.
            %
            %   S = obj.rehydrate(S) walks a jsondecode'd document body
            %   against its schema and coerces each declared field back to
            %   the shape the schema says it has. Returns S unchanged when
            %   the class is unknown here.
            %
            %   WHY THIS IS NEEDED, AND WHY IT IS THE READ SIDE THAT NEEDS IT
            %   ------------------------------------------------------------
            %   Found on a real session, 2026-08-14: seven documents that
            %   had validated on the way IN could not be read back out --
            %
            %       software: Field "entity.global_identifier" must be a struct.
            %
            %   NOTHING IS LOST ON WRITE. `entity.global_identifier` is a
            %   non-scalar `structure`, and a writer with nothing to say
            %   emits a 0x0 struct array ON PURPOSE (jSoftware.m:120,
            %   "present-and-empty rather than absent-and-guessed-at").
            %   `jsonencode` turns that into `[]`, which is a faithful
            %   record of "zero elements": the subfield NAMES were never
            %   document data, since an empty array has no elements to
            %   carry them. They are SCHEMA data.
            %
            %   The loss is entirely on decode. JSON cannot distinguish an
            %   empty array of objects from an empty array, so `jsondecode`
            %   must guess a MATLAB type and returns a 0x0 double. It
            %   guesses wrong only because it is not consulting the one
            %   thing that knows. That is T14 one layer down: anything a
            %   consumer must know in order to read a value is declared in
            %   the schema, so the schema is what restores the type.
            %
            %   WHY NOT LOOSEN THE VALIDATOR INSTEAD. Accepting `[]` for a
            %   structure field would silence the error without making the
            %   value right, and would leave the same document as a 0x0
            %   struct when freshly built and a 0x0 double when loaded --
            %   `numel` agreeing while `isstruct` disagreed, and
            %   `x(k).scheme` working on one and erroring on the other.
            %   Consumers would have to test provenance to know which they
            %   held, which is the drift rule ("a representation must not
            %   vary between datasets") broken by the storage layer.
            %
            %   TWO SHAPES ARE RESTORED, not one. The empty case is what
            %   was observed; the second is what would have been observed
            %   next. `jsondecode` returns a CELL ARRAY of structs, not a
            %   struct array, whenever the objects in a JSON array carry
            %   DIFFERENT keys -- which is exactly `subject_statement.conditions`
            %   (one entry with `count`, another with `quantity`), and every
            %   list of entries in the one entry shape conditions, covariates
            %   and method parameters share (T6) can be written that way.
            %
            %   NOT SILENT ABOUT WHAT IT CANNOT DO: an unknown class is
            %   returned unchanged rather than error, because reading must
            %   not be gated on a schema being present -- validation is
            %   where that error belongs, and it already raises there.
            %
            %   TWO LIMITS, NAMED RATHER THAN DISCOVERED LATER.
            %
            %   1. SCALAR `structure` fields are not coerced. Only the
            %      non-scalar case was observed, and a scalar struct does
            %      survive JSON (`{}` decodes to a 1x1 struct with no
            %      fields). A scalar field written as a literal `[]` would
            %      still reach the validator as `[]` -- which is the right
            %      outcome while no writer is known to do it, and the
            %      wrong one the moment one does.
            %
            %   2. COST. [RESOLVED 2026-10-06: resolvePlacement and
            %      superclasses are now memoised per class; see
            %      placementMemo.] `resolvePlacement` was recomputed per
            %      document and was not memoised, so this roughly doubles the schema
            %      walking a read already pays for (validateDocument makes
            %      the same call). Measured at nothing so far: the sessions
            %      this was found on hold tens of documents, and no corpus
            %      run has exercised it. Memoise before quoting a corpus
            %      timing, not after.
            arguments
                obj
                s (1,1) struct
            end
            className = '';
            if isfield(s, 'document_class') && isstruct(s.document_class) ...
                    && isfield(s.document_class, 'class_name')
                className = char(s.document_class.class_name);
            end
            if isempty(className) || ~obj.hasClass(className)
                return;
            end
            % A document STAMPED v1 ('did_v1') is a v1 document stored in a
            % V2 database (Decided by Jess Haley, 2026-10-24 [passthrough
            % stays v1: how]): its body is the v1 body, and reshaping it
            % against the V_eta class of the same name would change it.
            % Returned as stored. An unstamped body is rehydrated as before.
            if did2.schema.isV1Stamp(s, 'Explicit', true)
                return;
            end

            % `depends_on` first: it is the one non-`fields` member with the
            % same shape, and the same writer idiom produces it
            % (`struct('name', {}, 'value', {})`).
            if isfield(s, 'depends_on')
                s.depends_on = did2.schema.cache.coerceStructArray( ...
                    s.depends_on, {'name', 'value'});
            end

            % WHAT TO COERCE depends only on the class and the superclass
            % list the document declares (its value kind), so it is worked
            % out once per (class, superclasses) and remembered: worked out
            % per document it was most of rehydrate's cost, about 0.7 ms a
            % document (NDI-matlab run 42261433789: 35 s over 49,390
            % documents in one getprobes; resolvePlacementFor merged two
            % placement maps for every statement). Jess Haley, 2026-11-06:
            % "Speed can't be slower than v1." The plan keeps only the
            % blocks that have field definitions (a block contributed with
            % no field earns no fieldsByBlock entry; see the note below).
            names = {};
            hasSuper = isfield(s, 'document_class') && isfield(s.document_class, 'superclasses');
            if hasSuper
                try
                    names = obj.superclassClassNames(s.document_class.superclasses);
                catch
                    names = {char(0)};   % unreadable: its own key; kind '' below
                end
            end
            memoKey = [className '|' sprintf('%d|', hasSuper) strjoin(names, ',')];
            if isKey(obj.rehydrateMemo, memoKey)
                plan = obj.rehydrateMemo(memoKey);
            else
                plan = obj.rehydratePlan(s, className, hasSuper);
                obj.rehydrateMemo(memoKey) = plan;
            end
            % a v2 document is flat: its fields are its top level
            s = did2.schema.cache.coerceBlock(s, plan.defs{1});
        end

        function plan = rehydratePlan(obj, s, className, hasSuper)
            % rehydratePlan - the field definitions rehydrate coerces at the
            % top level of a (flat) document of CLASSNAME with the
            % superclasses S declares (see rehydrate). PLAN.blocks is {''}
            % (the document itself), PLAN.defs{1} the definitions.
            kind = '';
            if hasSuper
                try
                    kind = obj.documentValueKind(className, ...
                        obj.superclassClassNames(s.document_class.superclasses));
                catch
                    kind = '';   % validateDocument reports a bad kind; rehydrate only reshapes
                end
            end
            info = obj.resolvePlacementFor(className, kind);
            % one namespace: every declared field, read at the top level
            % (the block name '' stands for the document itself)
            entries = obj.flatEntries(info);
            plan = struct('blocks', {{''}}, 'defs', {{{entries.fieldDef}}});
        end

        function paths = matrixFieldPaths(obj, s)
            % matrixFieldPaths - where S's class declares a `matrix` field.
            %
            %   PATHS = obj.matrixFieldPaths(S) returns a cell of paths, each a
            %   cellstr of field names from the document root (the field
            %   first: a v2 document is flat, with no block),
            %   to every field of type `matrix` in S's class and value kind --
            %   e.g. {'method','parameters','matrix'}. A step through an
            %   array of structures is a step through each of its elements.
            %   Empty when the class is unknown here or declares none.
            %
            %   WHY: did2.document/toJSON writes a `matrix` value with every
            %   dimension present (data_body AMENDMENT 4, did-schema #88:
            %   "row-major as JSON nested arrays"), because `jsonencode`
            %   writes a 1xN row and an Nx1 column alike as a flat array and
            %   `jsondecode` reads every flat array back as a COLUMN -- so a
            %   row would come back transposed. The writer needs the schema to
            %   know which values are matrices, as rehydrate needs it to know
            %   which are arrays of structures. Class and kind are resolved
            %   exactly as rehydrate resolves them.
            arguments
                obj
                s (1,1) struct
            end
            paths = {};
            className = '';
            if isfield(s, 'document_class') && isstruct(s.document_class) ...
                    && isfield(s.document_class, 'class_name')
                className = char(s.document_class.class_name);
            end
            if isempty(className) || did2.schema.isV1Stamp(s, 'Explicit', true)
                return;   % a 'did_v1' body is not read against V_eta (see rehydrate)
            end
            unknownKey = ['?' className];
            if isKey(obj.matrixPathMemo, unknownKey)
                return;
            end
            if ~obj.hasClass(className)
                obj.matrixPathMemo(unknownKey) = {};
                return;
            end
            kind = '';
            if isfield(s.document_class, 'superclasses')
                try
                    kind = obj.documentValueKind(className, ...
                        obj.superclassClassNames(s.document_class.superclasses));
                catch
                    kind = '';   % validateDocument reports a bad kind
                end
            end
            memoKey = [className '|' kind];
            if isKey(obj.matrixPathMemo, memoKey)
                paths = obj.matrixPathMemo(memoKey);
                return;
            end
            info = obj.resolvePlacementFor(className, kind);
            % a flat document: paths start at the field, with no block
            entries = obj.flatEntries(info);
            paths = did2.schema.cache.matrixPathsIn({entries.fieldDef}, {});
            obj.matrixPathMemo(memoKey) = paths;
        end

        function tf = hasClass(obj, className)
            % hasClass - true when a schema file for CLASSNAME is readable.
            %   Asked rather than caught: `getClass` errors on a missing
            %   class, and using that error as control flow would swallow a
            %   genuinely malformed schema alongside an absent one.
            arguments
                obj
                className (1,:) char
            end
            if obj.loadedClasses.isKey(className)
                tf = true;
                return;
            end
            tf = isfile(obj.classFile(className));
        end

        function tf = sessionIdIsEdge(obj)
            % sessionIdIsEdge - true when `base` declares `session_id` as a
            %   depends_on EDGE rather than as a field.
            %
            %   did-schema V_eta_relation_inheritance_plan.md (2026-10-20,
            %   built ahead of signature): `base.session_id` became one
            %   required edge, `session_id`, to the session or dataset
            %   `entity` a document is stored with; that entity's base.id IS
            %   its session id. did-schema `main` declared the field until #88
            %   merged (2026-10-23), as does the pre-#73 tag v_eta-pre73.
            %   Every caller that writes
            %   or moves a session id asks here rather than assuming, as the
            %   builders ask which statement class the schema spells
            %   (+build/private/vetaNames.m), so one code base writes valid
            %   documents against either until every repository has moved.
            %
            %   ASKED OF THE SCHEMA, NOT INFERRED FROM A DOCUMENT: a v1 body
            %   carries the field whatever the target is. False when no
            %   `base` schema is readable (the field is the historical shape).
            arguments
                obj
            end
            tf = false;
            root = obj.rootClassName();
            if isempty(root)
                return;
            end
            s = obj.getClass(root);
            if ~isfield(s, 'depends_on') || isempty(s.depends_on)
                return;
            end
            deps = did2.schema.cache.asCellOfDefs(s.depends_on);
            for k = 1:numel(deps)
                d = deps{k};
                if isstruct(d) && isfield(d, 'name') && strcmp(char(d.name), 'session_id')
                    tf = true;
                    return;
                end
            end
        end

        function name = rootClassName(obj)
            % rootClassName - the schema's root class: `document` (did-schema
            %   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
            %   Haley, 2026-11-30 [flat document layout is the target]: "the
            %   root class is `document`, declaring `id` and
            %   `creation_timestamp` as top-level fields"), else `base` (the
            %   name before the switch), whichever the loaded set holds with
            %   no superclass. '' when neither is readable.
            %
            %   ASKED OF THE SCHEMA, so one code base reads the root of
            %   either schema.
            arguments
                obj
            end
            name = '';
            for c = {'document', 'base'}
                if obj.hasClass(c{1}) && isempty(obj.superclasses(c{1}))
                    name = c{1};
                    return;
                end
            end
        end

        function tf = sessionIsStated(obj)
            % sessionIsStated - true when the loaded schema's root class
            %   (`document`; `base` in an older set) declares no `session_id`,
            %   as a field or as an edge:
            %   a document's sessions are then stated by its links, never
            %   stored on it (did-schema docs/plans/did_v2_go_forward_class_audit.md,
            %   Decided by Jess Haley, 2026-11-30 [session membership is
            %   stated, not stored]).
            %
            %   ASKED OF THE SCHEMA, as sessionIdIsEdge is. On a schema whose
            %   root still declares the field or the edge it is false. When it
            %   is true,
            %   did2.build.document accepts 'SessionId' and writes nothing
            %   for it, and did2.convert.v1_to_v2 strips a v1 `base.session_id`
            %   from each v2 body it emits. NDI-matlab mirrors this predicate
            %   as ndi.v2.sessionIsStated.
            arguments
                obj
            end
            tf = false;
            for root = {'base', 'document'}
                if ~obj.hasClass(root{1})
                    continue;
                end
                s = obj.getClass(root{1});
                for list = {'fields', 'depends_on'}
                    if ~isfield(s, list{1}) || isempty(s.(list{1}))
                        continue;
                    end
                    defs = did2.schema.cache.asCellOfDefs(s.(list{1}));
                    for k = 1:numel(defs)
                        d = defs{k};
                        if isstruct(d) && isfield(d, 'name') && strcmp(char(d.name), 'session_id')
                            return;
                        end
                    end
                end
            end
            tf = true;
        end

        function [name, def, owner] = valueCellField(obj, className, kind)
            % valueCellField - the field that holds the value cell of a
            %   document of CLASSNAME with value kind KIND: its NAME, its
            %   field definition DEF, and the class that declares it, OWNER
            %   (the value kind that declares it). '' / [] / '' when
            %   the document holds no value cell.
            %
            %   ASKED OF THE SCHEMA. The cell is declared by
            %   the value kind in the document's chain (a descendant of
            %   `value`: the kind a direction lists, or the kind a named
            %   calculator or clock_alignment carries in its own chain). It is
            %   that class's own field named for the kind (did-schema
            %   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
            %   Haley, 2026-12-02 [a quantity cell is named for its kind]:
            %   `mass`, `ph`, `voltage`, ...), else its own field `value`
            %   (today's role field, did-schema `main`). The most derived
            %   kind in the chain wins.
            %
            %   A NAMED CALCULATOR THAT TAKES `value` DIRECTLY (a class
            %   `<name>_calculation` listing `value` among its own
            %   superclasses) declares its cell under the calculator's name,
            %   `<name>`, as [one real class per calculator] (Jess Haley,
            %   2026-12-11) names a calculator's result field: Decided by
            %   Jess Haley, 2026-12-16 [contrast sensitivity is its
            %   calculator's shape] moves the retired `contrast_sensitivity`
            %   kind's field into `contrast_sensitivity_calculation`, which
            %   takes `value` directly, so stored documents keep their
            %   `contrast_sensitivity` cell (Waltham-Data-Science/did-schema
            %   #591). A field named for the class itself, or `value`, is
            %   still read first. On a schema where the class takes the kind
            %   (did-schema `main` before #591) the kind's own field is found
            %   as before, so the same documents read on both.
            arguments
                obj
                className (1,:) char
                kind (1,:) char = ''
            end
            key = [className '|' kind];
            if isKey(obj.cellFieldMemo, key)
                hit = obj.cellFieldMemo(key);
                [name, def, owner] = hit{:};
                return;
            end
            name = '';
            def = [];
            owner = '';
            chain = obj.documentChain(className, kind);
            for k = 1:numel(chain)
                c = chain{k};
                if ~strcmp(c, 'value') && ~any(strcmp(obj.superclasses(c), 'value'))
                    continue;
                end
                own = obj.ownFields(c);
                byKind = [];
                byRole = [];
                for j = 1:numel(own)
                    if ~isstruct(own{j}) || ~isfield(own{j}, 'name')
                        continue;
                    end
                    if strcmp(char(own{j}.name), c)
                        byKind = own{j};
                    elseif strcmp(char(own{j}.name), 'value')
                        byRole = own{j};
                    end
                end
                byCalculator = [];
                calcName = obj.calculatorName(c);
                if isempty(byKind) && isempty(byRole) && ~isempty(calcName) ...
                        && obj.takesValueDirectly(c)
                    % a named calculator taking `value` directly: its cell
                    % is named for the calculator (see the header)
                    for j = 1:numel(own)
                        if isstruct(own{j}) && isfield(own{j}, 'name') ...
                                && strcmp(char(own{j}.name), calcName)
                            byCalculator = own{j};
                        end
                    end
                end
                if ~isempty(byKind)
                    name = c;
                    def = byKind;
                    owner = c;
                elseif ~isempty(byRole)
                    name = 'value';
                    def = byRole;
                    owner = c;
                elseif ~isempty(byCalculator)
                    name = calcName;
                    def = byCalculator;
                    owner = c;
                end
            end
            obj.cellFieldMemo(key) = {name, def, owner};
        end

        function name = calculatorName(obj, className) %#ok<INUSL>
            % calculatorName - '<name>' for a class named
            %   '<name>_calculation', '' otherwise. See valueCellField.
            arguments
                obj
                className (1,:) char
            end
            name = '';
            suffix = '_calculation';
            if numel(className) > numel(suffix) && endsWith(className, suffix)
                name = className(1:end - numel(suffix));
            end
        end

        function tf = takesValueDirectly(obj, className)
            % takesValueDirectly - true when CLASSNAME lists `value` among
            %   its OWN superclasses (not only through a value kind it
            %   descends from). See valueCellField.
            arguments
                obj
                className (1,:) char
            end
            tf = false;
            try
                s = obj.getClass(className);
            catch
                return;
            end
            if isstruct(s) && isfield(s, 'document_class') ...
                    && isfield(s.document_class, 'superclasses')
                tf = any(strcmp(obj.superclassClassNames(s.document_class.superclasses), 'value'));
            end
        end

        function [v, external, name] = valueCellIn(obj, s)
            % valueCellIn - a (flat) v2 document's value cell.
            %
            %   [V, EXTERNAL, NAME] = obj.valueCellIn(S): V is the cell S
            %   holds (in the field valueCellField names, at the top level of
            %   the flat document), or []
            %   when S holds none; EXTERNAL is true when the value's bytes are
            %   in data bodies: `external` true (did-schema [data_body flag is
            %   external], Jess Haley, 2026-12-01), declared by `value` and so
            %   at the top level of a flat document beside the cell, never in
            %   it ([external is declared on value, not in the kind cell],
            %   2026-12-03), or `data_body` true (the flag's name before
            %   [data_body flag is external], still read); NAME is
            %   the cell's field name. A document stamped did_v1, or of a class
            %   this schema does not hold, has none.
            arguments
                obj
                s (1,1) struct
            end
            v = [];
            external = false;
            name = '';
            if ~isfield(s, 'document_class') || ~isstruct(s.document_class) ...
                    || ~isfield(s.document_class, 'class_name') ...
                    || did2.schema.isV1Stamp(s, 'Explicit', true)
                return;
            end
            className = char(s.document_class.class_name);
            if ~obj.hasClass(className)
                return;
            end
            kind = '';
            if isfield(s.document_class, 'superclasses')
                try
                    kind = obj.documentValueKind(className, ...
                        obj.superclassClassNames(s.document_class.superclasses));
                catch
                    kind = '';
                end
            end
            name = obj.valueCellField(className, kind);
            % a v2 document is flat: the cell and the flag are at its top level
            if ~isempty(name) && isfield(s, name)
                v = s.(name);
            end
            for flag = {'external', 'data_body'}
                if isfield(s, flag{1})
                    d = s.(flag{1});
                    if (islogical(d) || isnumeric(d)) && ~isempty(d) && all(d(:))
                        external = true;
                    end
                end
            end
        end

        function tf = hasTimeModel(obj)
            % hasTimeModel - true when the loaded schema declares the time
            %   model's one time class: `time_reference` is concrete (not
            %   abstract) and declares a `value` of its own (did-schema #306;
            %   Decided by Jess Haley, 2026-11-30 [one time reference class],
            %   2026-12-01 [time fields are value start and end]).
            %
            %   ASKED OF THE SCHEMA, as sessionIdIsEdge is: the
            %   migration writes the time model's shape (step 3 of the
            %   time-model pass, did2.convert.resolveTimeModel) only on a
            %   schema that declares it. On did-schema `main` today
            %   `time_reference` is the abstract superclass of
            %   `relative_time_reference` and `absolute_time_reference`, it
            %   declares no `value`, and this is false: nothing changes.
            %   False when no `time_reference` schema is readable.
            arguments
                obj
            end
            tf = false;
            if ~obj.hasClass('time_reference')
                return;
            end
            if obj.classIsAbstract(obj.getClass('time_reference'))
                return;
            end
            own = obj.ownFields('time_reference');
            for k = 1:numel(own)
                f = own{k};
                if isstruct(f) && isfield(f, 'name') && strcmp(char(f.name), 'value')
                    tf = true;
                    return;
                end
            end
        end

        function tf = sourceUnitIsTerm(obj)
            % sourceUnitIsTerm - true when a dimensioned value's `source_unit`
            %   is declared an `ontology_term` rather than char.
            %
            %   did-schema V_eta_source_unit_plan.md (signed 2026-10-21):
            %   every `source_unit` became a bound term {node, name}, the
            %   unit's registered term with its label as the name. did-schema
            %   `main` declared char until #88 merged (2026-10-23), as does the
            %   pre-#73 tag v_eta-pre73. The
            %   builders read each field's own declaration (fillField), so
            %   this is for a CALLER that has to decide what to pass or how to
            %   read a stored value, as sessionIdIsEdge is for the session id.
            %
            %   ASKED OF THE SCHEMA: the cell's `source_unit` (the cell is
            %   `value`, or the field named for the kind) of the first of a
            %   few dimensioned value classes the schema has (time, length,
            %   mass, voltage, duration). The plan changed every declaration
            %   at once, so one answers for all. False when none is readable.
            arguments
                obj
            end
            tf = false;
            for c = {'time', 'length', 'mass', 'voltage', 'duration'}
                if ~obj.hasClass(c{1})
                    continue;
                end
                s = obj.getClass(c{1});
                if ~isfield(s, 'fields') || isempty(s.fields)
                    continue;
                end
                fields = did2.schema.cache.asCellOfDefs(s.fields);
                for k = 1:numel(fields)
                    f = fields{k};
                    % the value cell: `value` today, or the field named for
                    % the kind ([a quantity cell is named for its kind], Jess
                    % Haley, 2026-12-02; did-schema #414)
                    if ~(isstruct(f) && isfield(f, 'name') ...
                            && any(strcmp(char(f.name), {'value', c{1}})) ...
                            && isfield(f, 'fields') && ~isempty(f.fields))
                        continue;
                    end
                    sub = did2.schema.cache.asCellOfDefs(f.fields);
                    for j = 1:numel(sub)
                        d = sub{j};
                        if isstruct(d) && isfield(d, 'name') && strcmp(char(d.name), 'source_unit')
                            tf = isfield(d, 'type') && strcmp(char(d.type), 'ontology_term');
                            return;
                        end
                    end
                end
            end
        end

        function block = datumOrderBlock(obj)
            % datumOrderBlock - the class whose block declares `datum_order`.
            %
            %   did-schema PR #88 (Haley audit D-5, signed 2026-10-20) moved
            %   `datum_order` from `sampled_body` up to `data`, beside `keys`
            %   (`dimensions` since data_body AMENDMENT 6), so it describes
            %   whichever array the keys do: an inline value or a body's own;
            %   empty means F. did-schema `main` declared it on `sampled_body`
            %   until #88 merged (2026-10-23), as does the pre-#73 tag
            %   v_eta-pre73. A
            %   builder places a field by its declaration (fillField), so this
            %   is for a CALLER that writes or reads the block directly, as
            %   sessionIdIsEdge and sourceUnitIsTerm are for theirs.
            %
            %   ASKED OF THE SCHEMA: 'data' when `data` declares it, else
            %   'sampled_body' when that does, else '' (neither readable).
            arguments
                obj
            end
            block = '';
            for c = {'data', 'sampled_body'}
                if ~obj.hasClass(c{1})
                    continue;
                end
                own = obj.ownFields(c{1});
                for k = 1:numel(own)
                    f = own{k};
                    if isstruct(f) && isfield(f, 'name') && strcmp(char(f.name), 'datum_order')
                        block = c{1};
                        return;
                    end
                end
            end
        end

        function names = requiredDependencies(obj, className)
            % requiredDependencies - names of `depends_on` entries declared
            %   `mustBeNonEmpty` anywhere in CLASSNAME's chain (#37).
            %
            %   NUMBERED FAMILIES (`derived_from_#`, `time_reference_#`)
            %   ARE EXCLUDED, deliberately. `mustBeNonEmpty` cannot
            %   describe a family: a MISSING instance is not a blank one,
            %   and the checkable property is the instance COUNT, which
            %   the schema states as min_count/max_count and which #63
            %   measures REPORT-ONLY in did2.validate.silentLoss. Folding
            %   families in here would turn an unmeasured count into a
            %   gate.
            %
            %   This is the same rule silentLoss/requiredDependencies
            %   applies, so the census and the gate agree by construction
            %   on WHICH edges are at stake. testEnforceRequiredDependencies
            %   locks the two together on one document.
            arguments
                obj
                className (1,:) char
            end
            names = {};
            chain = obj.classChain(className);
            for k = 1:numel(chain)
                try
                    s = obj.getClass(chain{k});
                catch
                    continue;
                end
                if ~isfield(s, 'depends_on'); continue; end
                deps = s.depends_on;
                % jsondecode returns a CELL when the dependency objects in
                % one class do not all carry the same keys (normal now that
                % only numbered families declare min_count). Iterate
                % element-wise; `[deps{:}]` throws on mismatched fieldnames.
                if isstruct(deps)
                    items = num2cell(deps(:)');
                elseif iscell(deps)
                    items = deps(:)';
                else
                    continue;
                end
                for d = 1:numel(items)
                    dep = items{d};
                    if ~isstruct(dep) || ~isfield(dep, 'name') ...
                            || ~isfield(dep, 'mustBeNonEmpty')
                        continue;
                    end
                    if ~logical(dep.mustBeNonEmpty); continue; end
                    n = char(dep.name);
                    if contains(n, '#'); continue; end
                    if ~any(strcmp(names, n)); names{end+1} = n; end %#ok<AGROW>
                end
            end
        end

        function missing = unpopulatedRequiredDependencies(obj, body, className)
            % unpopulatedRequiredDependencies - the subset of
            %   requiredDependencies(CLASSNAME) that BODY leaves absent or
            %   blank (#37). BODY is a document body struct.
            %
            %   ABSENT AND BLANK ARE THE SAME ANSWER HERE. An edge that was
            %   never written and an edge written as '' both fail to name a
            %   referent, and the invented-empty-edge pattern produced both
            %   spellings depending on which migrator emitted the document.
            arguments
                obj
                body struct
                className (1,:) char
            end
            missing = {};
            required = obj.requiredDependencies(className);
            for k = 1:numel(required)
                if ~did2.schema.cache.edgeIsPopulated(body, required{k})
                    missing{end+1} = required{k}; %#ok<AGROW>
                end
            end
        end

        function fields = ownFields(obj, className)
            % ownFields - cell array of field defs the class declares
            %   directly (not inherited).
            arguments
                obj
                className (1,:) char
            end
            s = obj.getClass(className);
            if ~isstruct(s) || ~isfield(s, 'fields') || isempty(s.fields)
                fields = {};
                return;
            end
            fields = obj.toCellArray(s.fields);
        end

        function tagged = fieldsFor(obj, className)
            % fieldsFor - merged inherited fields tagged with the
            %   declaring class. Returns a struct array with fields
            %   `declaringClass` (char) and `fieldDef` (the schema's
            %   `fields` entry).
            arguments
                obj
                className (1,:) char
            end
            tagged = struct('declaringClass', {}, 'fieldDef', {});
            chain = obj.classChain(className);
            for k = 1:numel(chain)
                own = obj.ownFields(chain{k});
                for f = 1:numel(own)
                    tagged(end+1) = struct( ...
                        'declaringClass', chain{k}, ...
                        'fieldDef', own{f}); %#ok<AGROW>
                end
            end
        end

        function info = resolvePlacement(obj, className)
            % resolvePlacement - per-block field layout for a concrete
            %   class, honoring the per-field `placement` attribute
            %   (V_gamma_SPEC.md "Field placement"). For each field
            %   declared anywhere in the class chain, decides which
            %   property block hosts the field on instance bodies:
            %
            %     placement = "declaring_class" (default)
            %       -> hosted on the declaring class's block.
            %     placement = "concrete_class"
            %       -> hosted on the concrete (leaf) class's block.
            %         Only valid on fields declared by an abstract
            %         class.
            %
            %   Returns a struct with three fields:
            %
            %     info.blocksContributed
            %       cellstr of block names (each a class name in the
            %       chain) that contribute a property block on instance
            %       bodies. A concrete class always contributes. An
            %       abstract class contributes only if at least one of
            %       its own fields uses placement="declaring_class".
            %
            %     info.fieldsByBlock
            %       containers.Map keyed by block name; each value is a
            %       struct array with fields:
            %         .fieldDef        the raw schema field entry
            %         .declaringClass  the class that declared it
            %         .placement       'declaring_class' | 'concrete_class'
            %
            %     info.chain
            %       cellstr root-first class chain (same as classChain).
            %
            %   Raises did2:schema:* on:
            %     placementOnConcreteClass  field with placement="concrete_class"
            %                               declared by a non-abstract class.
            %     invalidPlacement          placement value other than the two
            %                               allowed strings.
            %     placementCollision        same field name lands twice in the
            %                               same block (either two ancestors
            %                               both place into the concrete-class
            %                               block, or any class redeclares a
            %                               name an ancestor has placed).
            %   Computed once per class and remembered (see placementMemo).
            %   INFO.fieldsByBlock is a containers.Map, a handle: the same
            %   map is handed to every caller, so callers must read it and
            %   never modify it. None does (checked 2026-10-06: cache.m,
            %   did2.build.document).
            arguments
                obj
                className (1,:) char
            end
            if isKey(obj.placementMemo, className)
                info = obj.placementMemo(className);
                return;
            end

            chain = obj.classChain(className);
            leaf  = className;

            entriesByBlock = containers.Map();
            blocksContributedSet = containers.Map();

            for k = 1:numel(chain)
                cls = chain{k};
                clsSchema = obj.getClass(cls);
                isAbstract = obj.classIsAbstract(clsSchema);
                own = obj.ownFields(cls);

                clsContributesOwnBlock = ~isAbstract;
                for f = 1:numel(own)
                    fdef = own{f};
                    fieldName = char(fdef.name);
                    placement = obj.fieldPlacement(fdef);

                    if strcmp(placement, 'concrete_class')
                        if ~isAbstract
                            error('did2:schema:placementOnConcreteClass', ...
                                ['Field "%s" on class "%s" sets ', ...
                                 'placement="concrete_class" but "%s" is ', ...
                                 'not abstract. placement="concrete_class" ', ...
                                 'is only valid on fields declared by ', ...
                                 'abstract classes (V_gamma_SPEC.md ', ...
                                 '"Field placement").'], ...
                                fieldName, cls, cls);
                        end
                        targetBlock = leaf;
                    elseif strcmp(placement, 'declaring_class')
                        targetBlock = cls;
                        clsContributesOwnBlock = true;
                    else
                        error('did2:schema:invalidPlacement', ...
                            ['Field "%s" on class "%s" has invalid ', ...
                             'placement value "%s". Allowed values are ', ...
                             '"declaring_class" and "concrete_class".'], ...
                            fieldName, cls, placement);
                    end

                    entry = struct( ...
                        'fieldDef',       fdef, ...
                        'declaringClass', cls, ...
                        'placement',      placement);

                    if isKey(entriesByBlock, targetBlock)
                        existing = entriesByBlock(targetBlock);
                        for j = 1:numel(existing)
                            if strcmp(existing(j).fieldDef.name, fieldName)
                                error('did2:schema:placementCollision', ...
                                    ['Field name "%s" collides in ', ...
                                     'block "%s" of class chain for ', ...
                                     '"%s": declared by "%s" ', ...
                                     '(placement="%s") and "%s" ', ...
                                     '(placement="%s"). No class in ', ...
                                     'the chain may declare a field ', ...
                                     'whose name matches a ', ...
                                     'placement="concrete_class" ', ...
                                     'declaration on any ancestor ', ...
                                     '(V_gamma_SPEC.md "Field placement").'], ...
                                    fieldName, targetBlock, leaf, ...
                                    existing(j).declaringClass, ...
                                    existing(j).placement, ...
                                    cls, placement);
                            end
                        end
                        existing(end+1) = entry; %#ok<AGROW>
                        entriesByBlock(targetBlock) = existing;
                    else
                        entriesByBlock(targetBlock) = entry;
                    end
                end

                if clsContributesOwnBlock
                    blocksContributedSet(cls) = true;
                end
            end

            % Preserve root-first chain order for blocksContributed.
            blocksContributed = {};
            for k = 1:numel(chain)
                if isKey(blocksContributedSet, chain{k})
                    blocksContributed{end+1} = chain{k}; %#ok<AGROW>
                end
            end

            info = struct();
            info.blocksContributed = blocksContributed;
            info.fieldsByBlock     = entriesByBlock;
            info.chain             = chain;
            obj.placementMemo(className) = info;
        end

        function loadAllSchemas(obj)
            % loadAllSchemas - parse every class schema under the schema
            %   directory (recursively; did2.schema.cache.classFilesIn) and
            %   populate the loaded-classes map. Skips non-class files
            %   (isClassFileName: *_meta.json, ndi_reserved_keys.json, ...).
            %   Used by the SQLite backend at open-time so queryablePaths
            %   returns a deterministic set independent of which classes
            %   have been touched so far in this session.
            names = obj.classFiles.keys();
            for k = 1:numel(names)
                name = names{k};
                if ~obj.loadedClasses.isKey(name)
                    obj.getClass(name);  % side effect: caches the parse.
                end
            end
        end

        function paths = queryablePaths(obj)
            % queryablePaths - the set of class-qualified queryable
            %   dot-paths declared by the schemas currently loaded in
            %   the cache. Used by the SQL backend to drive the
            %   generated columns (§3.2) and (eventually) the
            %   queryable_array_elem sidecar (§3.3).
            %
            %   Returns a struct with two fields:
            %     .scalar  - struct array; one entry per scalar queryable
            %                path. Each entry has:
            %                  .path           class-qualified dot-path
            %                                  (e.g., 'base.session_id').
            %                  .declaringClass declaring class name.
            %                  .fieldName      the field's own name.
            %                  .type           the schema's type string
            %                                  ('char', 'did_uid', ...).
            %                  .column         generated-column name
            %                                  ('q_' + path with '.' -> '_').
            %                  .affinity       SQLite type affinity for
            %                                  the column ('TEXT', 'REAL',
            %                                  or 'INTEGER').
            %     .array   - struct array; one entry per queryable scalar
            %                sub-field of an array-of-structure field.
            %                Each entry has:
            %                  .path           full '[*]'-bearing dot-path
            %                                  (e.g., 'demoArray.axes[*].unit').
            %                  .declaringClass declaring class name.
            %                  .parentField    the array-of-structure field
            %                                  name (e.g., 'axes').
            %                  .parentPath     class-qualified parent path
            %                                  (e.g., 'demoArray.axes').
            %                  .subField       the queryable sub-field name
            %                                  inside each element
            %                                  (e.g., 'unit').
            %                  .type           the sub-field's schema type
            %                                  string.
            %                  .affinity       SQLite type affinity for the
            %                                  sub-field ('TEXT', 'REAL',
            %                                  or 'INTEGER').
            %
            %   Run loadAllSchemas() first if you need a deterministic
            %   set independent of which classes have been touched.
            %
            %   A v2 document is flat, so a path is the document's own path,
            %   with no block: 'name', not 'entity.name'; `declaringClass`
            %   still names the class. Two classes that declare one name give
            %   one path ([one meaning per name, per-class constraints], Jess
            %   Haley, 2026-12-01: one meaning and one type; a query on it
            %   returns every class's match, [shared-name query allowed]). A
            %   path that two declarations give DIFFERENT affinities (a value
            %   slot typed differently by two value kinds) is left out of both
            %   lists, so it is read from the body (json_extract) and the
            %   in-memory recheck, never compared under one kind's affinity.
            scalar = struct('path', {}, 'declaringClass', {}, ...
                'fieldName', {}, 'type', {}, ...
                'column', {}, 'affinity', {});
            arrayPaths = struct('path', {}, 'declaringClass', {}, ...
                'parentField', {}, 'parentPath', {}, ...
                'subField', {}, 'type', {}, 'affinity', {});
            seenScalar = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            seenArray  = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            % the affinity each path was first seen with, and the
            % paths seen with more than one (left out, see above)
            seenAffinity = containers.Map('KeyType', 'char', 'ValueType', 'char');
            seenArrayAffinity = containers.Map('KeyType', 'char', 'ValueType', 'char');
            mixed = containers.Map('KeyType', 'char', 'ValueType', 'logical');

            keys = obj.loadedClasses.keys();
            for k = 1:numel(keys)
                className = keys{k};
                schema = obj.loadedClasses(className);
                if ~isstruct(schema) || ~isfield(schema, 'fields') ...
                        || isempty(schema.fields)
                    continue;
                end
                own = obj.toCellArray(schema.fields);
                for f = 1:numel(own)
                    fieldDef = own{f};
                    path = char(fieldDef.name);   % a flat document's own path
                    [sc, ar] = obj.collectFieldPaths(fieldDef, className, path);
                    for i = 1:numel(sc)
                        if seenScalar.isKey(sc(i).path)
                            if ~strcmp(seenAffinity(sc(i).path), sc(i).affinity)
                                mixed(sc(i).path) = true;
                            end
                            continue;
                        end
                        seenScalar(sc(i).path) = true;
                        seenAffinity(sc(i).path) = sc(i).affinity;
                        scalar(end+1) = sc(i); %#ok<AGROW>
                    end
                    for i = 1:numel(ar)
                        if seenArray.isKey(ar(i).path)
                            if ~strcmp(seenArrayAffinity(ar(i).path), ar(i).affinity)
                                mixed(ar(i).path) = true;
                            end
                            continue;
                        end
                        seenArray(ar(i).path) = true;
                        seenArrayAffinity(ar(i).path) = ar(i).affinity;
                        arrayPaths(end+1) = ar(i); %#ok<AGROW>
                    end
                end
            end

            if mixed.Count > 0 && ~isempty(scalar)
                scalar = scalar(~isKey(mixed, {scalar.path}));
            end
            if mixed.Count > 0 && ~isempty(arrayPaths)
                arrayPaths = arrayPaths(~isKey(mixed, {arrayPaths.path}));
            end
            paths = struct('scalar', {scalar}, 'array', {arrayPaths});
        end

        function doc = buildBlankDocument(obj, className, kind)
            % buildBlankDocument - blank v2 document in the flat wire
            %   shape (every field at the top level). Mints a fresh did_uid
            %   for `id` and the current UTC timestamp for `datestamp`
            %   when the root declares them.
            %   KIND names the value kind of a statement direction that
            %   takes one (see documentValueKind); default none.
            arguments
                obj
                className (1,:) char
                kind (1,:) char = ''
            end
            doc = struct();
            schema = obj.getClass(className);
            schemaDC = schema.document_class;

            ancestors = obj.documentAncestors(className, kind);
            sc = struct('class_name', {}, 'class_version', {});
            for k = 1:numel(ancestors)
                ancDC = obj.getClass(ancestors{k}).document_class;
                sc(end+1) = struct( ...
                    'class_name', char(ancDC.class_name), ...
                    'class_version', char(ancDC.class_version)); %#ok<AGROW>
            end
            doc.document_class = struct( ...
                'class_name', char(schemaDC.class_name), ...
                'class_version', char(schemaDC.class_version), ...
                'superclasses', sc, ...
                'schema_version', did2.schema.v2Stamp());

            doc.depends_on = struct('name', {}, 'document_id', {});

            % A v2 document is flat: the fields every contributing class
            % gives (placement-resolved: the class's own declaring-class
            % fields plus any concrete-class-placed fields from abstract
            % ancestors when this is the leaf) are its top level. A name
            % two classes of the chain declare is written once (one meaning
            % per name), with the first blank in chain order.
            info = obj.resolvePlacementFor(className, kind);
            for k = 1:numel(info.blocksContributed)
                blockClass = info.blocksContributed{k};
                block = obj.buildBlockFromEntries(blockClass, info.fieldsByBlock);
                names = fieldnames(block);
                for j = 1:numel(names)
                    if ~isfield(doc, names{j})
                        doc.(names{j}) = block.(names{j});
                    end
                end
            end
        end

        function validateDocument(obj, docOrStruct)
            % validateDocument - raise did2:validation:* on a
            %   non-conforming document. Accepts a did2.document or a
            %   plain struct.
            arguments
                obj
                docOrStruct
            end
            if isa(docOrStruct, 'did2.document')
                s = docOrStruct.toStruct();
            elseif isstruct(docOrStruct)
                s = docOrStruct;
            else
                error('did2:validation:badInput', ...
                    'validateDocument expects a did2.document or a struct, got %s.', ...
                    class(docOrStruct));
            end
            if ~isfield(s, 'document_class') || ~isstruct(s.document_class)
                error('did2:validation:missingClassName', ...
                    'Document has no document_class header; cannot validate.');
            end
            dc = s.document_class;
            if ~isfield(dc, 'class_name') || isempty(dc.class_name)
                error('did2:validation:missingClassName', ...
                    'Document has no document_class.class_name; cannot validate.');
            end
            % A document STAMPED v1 ('did_v1') is a v1 document carried into
            % a V2 database (Decided by Jess Haley, 2026-10-24 [passthrough
            % stays v1: how]); V_eta is not its contract, so it is never
            % validated against the V_eta class of the same name (rehydrate
            % and the database skip it the same way).
            if did2.schema.isV1Stamp(s, 'Explicit', true)
                return;
            end
            className = char(dc.class_name);
            classSchema = obj.getClass(className);
            if isfield(classSchema, 'document_class') ...
                    && isstruct(classSchema.document_class) ...
                    && isfield(classSchema.document_class, 'abstract') ...
                    && classSchema.document_class.abstract == true
                error('did2:validation:abstractInstantiation', ...
                    ['Class "%s" is declared abstract; documents must ' ...
                     'instantiate a concrete subclass.'], className);
            end
            % V_gamma_SPEC §"Validation checklist": the
            % document_class.superclasses snapshot must equal the chain
            % derived from the schema files (same set, same order,
            % class-name-by-class-name). buildBlankDocument and the
            % v1->v2 migrator both honour this by construction; this
            % check catches hand-built docs and serialisers that emit
            % only the immediate parent — a truncated chain breaks
            % isa-style queries downstream (e.g., classLineage on the
            % cloud), so flag it at the boundary.
            if ~isfield(dc, 'superclasses')
                error('did2:validation:missingSuperclasses', ...
                    ['document_class.superclasses is required (empty ' ...
                     '[] for base). Class "%s" expects %d entries.'], ...
                    className, numel(obj.superclasses(className)));
            end
            declaredAncestors = obj.superclassClassNames(dc.superclasses);
            % Composition (did-schema V_eta_entity_composition_plan.md
            % sec. 1): a statement direction lists its value kind's chain
            % after its own, so the expected snapshot depends on which kind.
            kind = obj.documentValueKind(className, declaredAncestors);
            expectedAncestors = obj.documentAncestors(className, kind);
            if numel(declaredAncestors) ~= numel(expectedAncestors) ...
                    || ~all(cellfun(@strcmp, declaredAncestors, expectedAncestors))
                error('did2:validation:superclassesChainMismatch', ...
                    ['document_class.superclasses for "%s" is {%s} but ' ...
                     'the schema chain is {%s}. v2 requires the ' ...
                     'snapshot to match the schema-derived chain ' ...
                     'class-name-by-class-name.'], ...
                    className, ...
                    strjoin(declaredAncestors, ', '), ...
                    strjoin(expectedAncestors, ', '));
            end
            % Placement-aware: a class in the chain whose declared
            % fields are all `placement: "concrete_class"` does not
            % contribute a body block. Inherited fields routed onto the
            % concrete leaf's block are validated there against their
            % declaring class's field definition.
            info = obj.resolvePlacementFor(className, kind);
            % [gap accepted when the report lists it] (Jess Haley,
            % 2026-11-01, did-schema did_v2_go_forward_class_audit.md): a
            % required field may be absent only when the migration run's
            % report lists it for this document (did2.convert.migrationReport;
            % [migration record] dropped base.needs_info), and a gap must name
            % a fact the document does not give.
            [excused, gapProblems] = did2.schema.reportedGaps(s);
            if ~isempty(gapProblems)
                error('did2:validation:badGap', '%s.', ...
                    strjoin(gapProblems, '; '));
            end
            % a v2 document is flat: one namespace, no class blocks
            obj.validateFlatFields(s, info, excused);
            % ---- #37: required depends_on edges --------------------------
            % LAST, on purpose. Every check above predates this one, and a
            % document that already fails one of them must keep failing for
            % the SAME reason -- otherwise flipping this switch silently
            % rewrites the quarantine-reason histogram for documents whose
            % problem is something else entirely.
            %
            % ARMED BY DEFAULT since 2026-08-10 (team's call). This comment
            % previously said switching it on "before those are repaired turns
            % the 0-quarantine gate red" -- that is still TRUE and is now the
            % INTENDED outcome, not a reason to wait. The last measured census
            % (corpus run 31415147934, 02854c7) found 7,233 empty required
            % edges across six corpora; expect them as quarantines, read them
            % PER CLASS out of v1_to_v2/printSummary, and repair against that.
            if did2.schema.cache.strictMode('RequiredDependencies')
                missingDeps = obj.unpopulatedRequiredDependencies(s, className);
                if ~isempty(kind)
                    missingDeps = unique([missingDeps, ...
                        obj.unpopulatedRequiredDependencies(s, kind)], 'stable');
                end
                if ~isempty(missingDeps)
                    error('did2:validation:emptyRequiredDependency', ...
                        ['Class "%s" declares depends_on %s as ' ...
                         'mustBeNonEmpty, and the document leaves ' ...
                         'them absent or empty. A required edge that ' ...
                         'names no referent is a document about ' ...
                         'nobody.'], ...
                        className, ...
                        ['{' strjoin(missingDeps, ', ') '}']);
                end
            end
            % ---- value_inline_or_body (did-schema data_body AMENDMENT 5) ---
            % Jess Haley, signed 2026-10-21: a value is inline (its value
            % cell filled) or in data bodies (`external` true, `data_body`
            % before [data_body flag is external]), never neither; a
            % statement may instead take its value from a shared value
            % document through a non-empty `value_id` edge (clarification,
            % same day). The rule on `value` replaces the per-class required
            % `value` of nine classes, which is why this switch is ARMED BY
            % DEFAULT: disarmed, those nine would validate with no value at
            % all. LAST, like #37, so a document failing an older check keeps
            % failing for the same reason.
            if did2.schema.cache.strictMode('ValueInlineOrBody') ...
                    && obj.valueIsNowhere(s, info, [{className}, expectedAncestors])
                error('did2:validation:valueNowhere', ...
                    ['Class "%s" is a value (rule value_inline_or_body): its ' ...
                     'value cell is empty, `external` is not true, and no ' ...
                     '`value_id` edge names a shared value document, so the ' ...
                     'value is nowhere.'], className);
            end
            % ---- [allowed units are source units] (Jess Haley, 2026-10-29) ---
            % with [allowed units are closed source_unit lists] (2026-10-27):
            % a quantity's source_unit is one its variable's unit_bindings
            % row admits (did2.schema.unitBindingProblems). DISARMED by
            % default (strictMode, UnitBindings). LAST, like the two above.
            if did2.schema.cache.strictMode('UnitBindings')
                unitProblems = did2.schema.unitBindingProblems(s, obj.bindingRegistry);
                if ~isempty(unitProblems)
                    error('did2:validation:unitOutsideSet', ...
                        ['Class "%s": %s. The units a source may give a ' ...
                         'variable are did-schema binding_registry_meta.json ' ...
                         '`unit_bindings`, changed through review.'], ...
                        className, strjoin(unitProblems, '; '));
                end
            end
        end
    end

    methods (Static)
        function [s, changed] = markKindCell(s, className)
            % markKindCell - S (a parsed class) with the slots of its own
            %   cell named for CLASSNAME marked `kind_cell_slot`, when the
            %   class descends directly from `value` (see getClass).
            changed = false;
            if ~isfield(s, 'document_class') || ~isfield(s.document_class, 'superclasses') ...
                    || isempty(s.document_class.superclasses) || ~isfield(s, 'fields') ...
                    || isempty(s.fields)
                return;
            end
            sc = s.document_class.superclasses;
            if iscell(sc); sc = [sc{:}]; end
            if ~isstruct(sc) || ~isfield(sc, 'class_name') || ~any(strcmp({sc.class_name}, 'value'))
                return;
            end
            defs = did2.schema.cache.asCellOfDefs(s.fields);
            for k = 1:numel(defs)
                d = defs{k};
                if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), className) ...
                        || ~isfield(d, 'fields') || isempty(d.fields)
                    continue;
                end
                subs = did2.schema.cache.asCellOfDefs(d.fields);
                for j = 1:numel(subs)
                    subs{j}.kind_cell_slot = true;
                end
                d.fields = subs;
                defs{k} = d;
                changed = true;
            end
            if changed
                s.fields = defs;
            end
        end

        function n = readingsOf(el, subs, canonNames, shapeKind)
            % readingsOf - how many readings the value cell EL holds: the
            %   numbers in its canonical field (the fields CANONNAMES lists,
            %   else those did2.schema.numericShapeFields marks `series`, a
            %   count's `count`), else in its source_numeric; 1 for a cell
            %   embedded elsewhere, whose fields hold one number each; 0 when
            %   it states no number. A statistic holds one number per reading
            %   ([a value carries its statistics], Jess Haley, 2026-12-27).
            n = 0;
            names = cellfun(@(d) char(d.name), subs, 'UniformOutput', false);
            isSeries = cellfun(@(d) isfield(d, 'series') && isequal(d.series, true), subs);
            if strcmp(shapeKind, 'count')
                canon = {'count'};
            elseif ~isempty(canonNames)
                canon = cellstr(canonNames);
            else
                canon = setdiff(names(isSeries), {'source_numeric'}, 'stable');
            end
            for k = 1:numel(canon)
                if isfield(el, canon{k}) && ~isempty(el.(canon{k})) ...
                        && (isnumeric(el.(canon{k})) || islogical(el.(canon{k})))
                    n = numel(el.(canon{k}));
                    return;
                end
            end
            if isfield(el, 'source_numeric') && isnumeric(el.source_numeric) ...
                    && ~isempty(el.source_numeric)
                n = numel(el.source_numeric);
            end
        end

        function tf = declaresLogicalBlock(fieldDef)
            % declaresLogicalBlock - true when FIELDDEF (a `value` field
            %   definition) declares the block {logical: boolean} and nothing
            %   else: logical's value in the numeric shape ([one shape for
            %   measured numbers], Jess Haley, 2026-11-17, did-schema
            %   did_v2_numeric_shape_plan.md section 3, logical.value.logical),
            %   as did-schema declares it once the bare boolean (the old
            %   shape) is removed (section 9 step 4, did-schema#346).
            tf = false;
            if ~isstruct(fieldDef) || ~isfield(fieldDef, 'fields') || isempty(fieldDef.fields)
                return;
            end
            subs = fieldDef.fields;
            if isstruct(subs)
                subs = num2cell(reshape(subs, 1, []));
            end
            tf = numel(subs) == 1 && isstruct(subs{1}) && isfield(subs{1}, 'name') ...
                && strcmp(char(subs{1}.name), 'logical') && isfield(subs{1}, 'type') ...
                && strcmp(char(subs{1}.type), 'boolean');
        end

        function obj = shared(varargin)
            % shared - return the process-wide cache singleton.
            persistent instance
            if nargin == 1 && ischar(varargin{1}) && strcmp(varargin{1}, '-reset')
                instance = [];
                obj = [];
                return;
            end
            if isempty(instance) || ~isvalid(instance)
                if nargin >= 1 && ~isempty(varargin{1})
                    schemaPath = varargin{1};
                else
                    schemaPath = did2.schema.cache.defaultSchemaPath();
                end
                instance = did2.schema.cache(schemaPath);
            end
            obj = instance;
        end

        function setSchemaPath(schemaPath)
            % setSchemaPath - rebuild the singleton at a new schema path.
            arguments
                schemaPath (1,:) char
            end
            did2.schema.cache.shared('-reset');
            did2.schema.cache.shared(schemaPath);
        end

        function sid = sessionIdOf(body)
            % sessionIdOf - the session id a document body carries, in
            %   either shape: BODY's `base.session_id` field when it has one
            %   (even blank), else -- when it has NO such field -- the id its
            %   `session_id` depends_on edge names, else ''. BODY
            %   is a body struct or a did2.document.
            %
            %   TWO SHAPES, ONE ANSWER. did_v1 and V_eta before 2026-10-20
            %   store the session id as the field; V_eta after did-schema
            %   V_eta_relation_inheritance_plan.md stores it as the edge,
            %   whose target is the session (or dataset) entity, and that
            %   entity's base.id IS the session id -- so the two are the
            %   same string. The FIELD is read first: a body on its way
            %   through the migration still carries it, and it is the
            %   authority until did2.convert.v1_to_v2 moves it onto the edge.
            %   The edge's target is read under all three keys, as
            %   edgeIsPopulated reads it. See also sessionIdIsEdge.
            arguments
                body   % a struct or a did2.document
            end
            sid = '';
            if isa(body, 'did2.document')
                body = body.toStruct();
            end
            if ~isstruct(body) || ~isscalar(body)
                return;
            end
            if isfield(body, 'base') && isstruct(body.base) && isscalar(body.base) ...
                    && isfield(body.base, 'session_id')
                % A body that HAS the field answers from it, even blank: on
                % the field shape a `session_id` edge some classes declare
                % (an epoch's) names the session DOCUMENT, a different id.
                sid = char(body.base.session_id);
                return;
            end
            if ~isfield(body, 'depends_on') || isempty(body.depends_on)
                return;
            end
            deps = body.depends_on;
            for k = 1:numel(deps)
                if iscell(deps)
                    d = deps{k};
                else
                    d = deps(k);
                end
                if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), 'session_id')
                    continue;
                end
                for key = {'document_id', 'value', 'id'}
                    if isfield(d, key{1}) && ~isempty(d.(key{1}))
                        sid = char(d.(key{1}));
                        return;
                    end
                end
            end
        end

        function resetSingleton()
            % resetSingleton - drop the cached singleton.
            did2.schema.cache.shared('-reset');
        end

        function out = strictMode(varargin)
            % strictMode - read or set the #32/#37/#38 enforcement switches.
            %
            %   S = strictMode()               all switches, as a struct
            %   TF = strictMode(NAME)          one switch
            %   PREV = strictMode(NAME, TF)    set one, return its PREVIOUS
            %                                  value (so a test can restore)
            %   S = strictMode('-reset')       re-read the environment
            %
            %   SWITCHES
            %     RequiredDependencies  #37. mustBeNonEmpty on a depends_on
            %                           entry rejects, raising
            %                           did2:validation:emptyRequiredDependency.
            %     NonVacuousFields      #38. A required field whose every
            %                           leaf is blank rejects, raising
            %                           did2:validation:vacuousField.
            %     TermRegistry          T19. did2.build refuses a term the
            %                           schema's term registry does not
            %                           hold, raising
            %                           did2:build:unregisteredTerm. ARMED;
            %                           DID_ENFORCE_TERM_REGISTRY=0 disarms.
            %     QuantityShape         [quantity reference type] (Jess
            %                           Haley, 2026-10-27). A value cell at
            %                           any depth with an undeclared field or
            %                           a field of the wrong type rejects,
            %                           raising did2:validation:quantityShape.
            %                           ARMED; DID_ENFORCE_QUANTITY_SHAPE=0
            %                           disarms.
            %     UnitBindings          [allowed units are closed
            %                           source_unit lists] (2026-10-27) and
            %                           [allowed units are source units]
            %                           (2026-10-29), Jess Haley. A
            %                           source_unit outside its variable's
            %                           did-schema `unit_bindings` list
            %                           rejects, raising
            %                           did2:validation:unitOutsideSet.
            %                           ARMED (2026-11-01, [unit lists
            %                           widened then armed]);
            %                           DID_ENFORCE_UNIT_BINDINGS=0
            %                           disarms (see the switch).
            %     RetiredClasses        did2.build refuses a new document of
            %                           a class the schema's
            %                           class_disposition_meta.json lists
            %                           as retired, raising
            %                           did2:build:retiredClass. ARMED;
            %                           DID_ENFORCE_RETIRED_CLASSES=0
            %                           disarms. did2.convert leaves it
            %                           as set ([retired classes leave V2]
            %                           step 4).
            %
            %   BOTH ARE NOW ARMED (2026-08-10, team's call) -- and they were
            %   armed on OPPOSITE evidence, which must not be flattened out.
            %
            %   NonVacuousFields: cost measured, and it is ZERO. Corpus run
            %   31415147934 reports "0 vacuous required field(s)" on all six
            %   corpora across 562,448 documents. Nothing we have ever
            %   migrated trips it, so arming it buys a whole class of silent
            %   defect for no quarantine.
            %
            %   RequiredDependencies: cost measured, and it is NOT zero. The
            %   same run reports 7,233 empty required edges --
            %   stimulus_presentation.element_id 2,670 and
            %   (pre-#88) image_observation.subject_id 4,563. IT IS ARMED ANYWAY, on the
            %   team's explicit instruction: "Arm it. We want to see issues so
            %   we can fix them." So EXPECT THE CORPUS GATES TO GO RED. (The
            %   image_stack guard post-dates that run, so the 4,563 row may
            %   already be lower -- unmeasured either way.)
            %
            %   This REVERSES the older rule stated here, that a gate must not
            %   be armed ahead of the repairs it grades. That rule was right
            %   about the consequence, and the team accepted the consequence
            %   deliberately: a visible red is the point, because the
            %   alternative is a hollow document that passes silently.
            %
            %   Because #37 will sit red for a while, the reds have to stay
            %   READABLE: did2.convert.v1_to_v2/printSummary rolls quarantines
            %   up PER CLASS AND REASON, denominator first, so a NEW offender
            %   is distinguishable from the two known rows on the day it
            %   appears.
            %
            %   THE CAVEAT ON ARMING, stated because "0 measured" is weaker
            %   than "0 possible": the corpora are a SAMPLE, and the census's
            %   field scan does not share a denominator with the validator's
            %   (the census inspects only blocks that already host the field;
            %   the validator also reaches required fields whose block is
            %   missing entirely). A dataset still waiting to migrate could
            %   trip it. That is the intended outcome -- a loud quarantine
            %   beats a document that validates while saying nothing -- and
            %   the env var below turns it off if an operator needs it to.
            %
            %   Environment overrides, read once per process (or per
            %   '-reset'), so a CI job can arm a switch without a code
            %   change:
            %     DID_ENFORCE_REQUIRED_DEPENDENCIES
            %     DID_ENFORCE_NONVACUOUS_FIELDS
            %     DID_ENFORCE_BINDING_CONFORMANCE
            %   All three are ARMED by default: '0', 'false', 'no' or 'off'
            %   (any case) DISARM one, and anything else, including unset
            %   and a typo, leaves it armed (envFlagIsOff: a default-on
            %   switch stays on through a typo).
            %   RelationEndpointTypes (VH-Lab/DID-matlab#642) is ARMED by
            %   default too, the same envFlagIsOff shape:
            %   DID_ENFORCE_RELATION_ENDPOINT_TYPES=0/false/no/off disarms it.
            %
            %     BindingConformance   #32 (T8). A `constraints.binding`
            %                          that states BOTH strength:required
            %                          and something checkable rejects a
            %                          value that does not conform, with
            %                          did2:validation:bindingValueMissing,
            %                          :bindingNodeMalformed or
            %                          :bindingValueNotInSet. Armed by
            %                          default since 2026-12 on a measured
            %                          cost of 0; see the comment on its
            %                          entry below.
            persistent state
            if isempty(state) || (nargin == 1 && isequal(varargin{1}, '-reset'))
                state = struct( ...
                    ... ARMED BY DEFAULT 2026-08-10, on the team's call:
                    ... "Arm it. We want to see issues so we can fix them."
                    ... Same envFlagIsOff shape as NonVacuousFields, so only an
                    ... explicit 0/false/no/off disarms it and a typo leaves the
                    ... gate ARMED.
                    ...
                    ... THIS ONE IS ARMED AGAINST ITS MEASUREMENT, NOT WITH IT,
                    ... and that is the whole point of the decision. Corpus run
                    ... 31415147934 reports 7,233 empty required edges --
                    ... stimulus_presentation.element_id 2,670 and
                    ... image_observation.subject_id 4,563 -- so unlike #38 this
                    ... switch has a KNOWN, NON-ZERO cost and the corpus gates
                    ... are EXPECTED TO GO RED. The team wants that visibility
                    ... rather than a silent hollow document. (The image_stack
                    ... guard post-dates that run, so the 4,563 row may already
                    ... be lower; nobody has measured it since.)
                    ...
                    ... BECAUSE IT WILL SIT RED FOR A WHILE, the failure has to
                    ... stay READABLE: v1_to_v2/printSummary rolls quarantines up
                    ... PER CLASS AND REASON with the denominator first, so a NEW
                    ... offender is distinguishable from the two known rows. A
                    ... permanently-red gate that says only "7,233" teaches
                    ... people to ignore it.
                    'RequiredDependencies', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_REQUIRED_DEPENDENCIES'), ...
                    ... ARMED BY DEFAULT 2026-08-10, on the team's call. The
                    ... env var can still turn it OFF, which is why the default
                    ... is OR'd rather than replaced: an operator who needs a
                    ... corpus to migrate past a vacuity failure sets
                    ... DID_ENFORCE_NONVACUOUS_FIELDS=0 and gets the old
                    ... behaviour, without editing source.
                    ...
                    ... THE EVIDENCE FOR ARMING IT: zero cost, MEASURED. Corpus
                    ... run 31415147934 reports "0 vacuous required field(s)"
                    ... on all six corpora over 562,448 documents. So nothing
                    ... in anything we have ever migrated trips this, and
                    ... arming it costs no quarantine today while making a
                    ... whole class of silent defect impossible tomorrow.
                    ...
                    ... AND THE CAVEAT, which is why this is a decision and not
                    ... a cleanup: the corpora are a SAMPLE, and the census's
                    ... field scan and the validator's do NOT share a
                    ... denominator -- the census inspects only blocks that
                    ... already host the field, while the validator also
                    ... reaches required fields whose block is missing
                    ... entirely. So "0 measured" is weaker than "0 possible".
                    ... A dataset still waiting to migrate could trip it, and
                    ... the intended outcome then is a LOUD quarantine rather
                    ... than a document that validates while saying nothing.
                    'NonVacuousFields', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_NONVACUOUS_FIELDS'), ...
                    ... #32 (T8). ARMED BY DEFAULT (2026-12), the same
                    ... ~envFlagIsOff shape as the two switches above: only an
                    ... explicit 0/false/no/off disarms it, and a typo leaves it
                    ... armed. It reaches bound fields at any depth
                    ... (validateNestedBindings).
                    ...
                    ... Armed under two decisions of Jess Haley, 2026-12-03
                    ... (did-schema did_v2_go_forward_class_audit.md):
                    ... [binding check armed after a corpus count] -- "if it
                    ... refuses nothing, it is armed by default" -- and
                    ... [nested check lands before arming] step (4) -- armed
                    ... once every name-only variable writers emit has a
                    ... registered term. Tracked in
                    ... Waltham-Data-Science/did-schema#89.
                    ...
                    ... MEASURED COST, armed:
                    ...  - DID corpora: 0 quarantined on every corpus
                    ...    (DID-matlab#601 head 94ecf18e; earlier B1 count
                    ...    Test code 47174724428, Soph 47174728919).
                    ...  - NDI-matlab V2 with DID_ENFORCE_BINDING_CONFORMANCE=1
                    ...    (branch claude/armed-binding-final-ndi): NDI test
                    ...    suite run 48584628192 success, Haley import
                    ...    48584640960 success, end-to-end 48612795566
                    ...    success, Dab 48601307548 with 0
                    ...    bindingNodeMalformed (its two failures were
                    ...    unrelated and are fixed on V2 by NDI-matlab#1390
                    ...    and #1383). The last name-only writer was fixed by
                    ...    NDI-matlab#1391 (51fda4cf).
                    ...
                    ... The same caveat as NonVacuousFields: the corpora are a
                    ... SAMPLE, so "0 measured" is weaker than "0 possible". A
                    ... dataset still to migrate, or a writer outside these
                    ... suites, could trip it; the intended outcome then is a
                    ... loud refusal, and DID_ENFORCE_BINDING_CONFORMANCE=0
                    ... turns it off if an operator needs to.
                    'BindingConformance', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_BINDING_CONFORMANCE'), ...
                    ... Tenet T19 (DID-schema V_eta_term_registry_plan.md,
                    ... Jess Haley 2026-10-20: "error until the term is
                    ... registered"). ARMED BY DEFAULT: did2.build refuses an
                    ... ontology term in a vocabulary slot (a variable, method,
                    ... unit, condition, parameter or key) that the schema's
                    ... term registry does not hold. Only did2.build reads it;
                    ... did2.convert.v1_to_v2 and the batch passes leave it
                    ... as the caller set it ([early migration pieces fixed]
                    ... item 3, VH-Lab/DID-matlab#486: the check stays on
                    ... during migration), except resolveEpochProbemap until
                    ... VH-Lab/DID-matlab#566 arms it. A
                    ... schema with no registry (did-schema main) checks
                    ... nothing. DID_ENFORCE_TERM_REGISTRY=0 turns it off.
                    'TermRegistry', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_TERM_REGISTRY'), ...
                    ... Decided by Jess Haley, 2026-10-24 [V2 builder refuses
                    ... retired] (did-schema V_eta_go_forward_class_audit.md):
                    ... "did2.build refuses to create a new document of a class
                    ... whose disposition is retire, naming its replacement
                    ... where one is recorded; reading v1 and the generic
                    ... migration are not affected." ARMED BY DEFAULT, like
                    ... TermRegistry. Only did2.build reads it; did2.convert
                    ... leaves it as set (the generic migration's exception
                    ... was removed by [retired classes leave V2] step 4,
                    ... Jess Haley, 2026-10-25). A schema with no
                    ... class_disposition_meta.json refuses nothing.
                    ... DID_ENFORCE_RETIRED_CLASSES=0 turns it off.
                    'RetiredClasses', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_RETIRED_CLASSES'), ...
                    ... did-schema data_body AMENDMENT 5 (rule
                    ... value_inline_or_body on `value`, Jess Haley, signed
                    ... 2026-10-21). ARMED BY DEFAULT because the rule REPLACES
                    ... a required `value` on nine classes (term, date, logical,
                    ... polynomial, model_fit, tuning_curve, contrast_sensitivity,
                    ... harmonic_component, receptive_field): off, those would
                    ... validate empty. For the other value classes the cost is
                    ... NOT YET MEASURED on a corpus; a value document that says
                    ... nothing now quarantines, which is the rule's intent.
                    ... A schema whose `value` does not declare the rule checks
                    ... nothing. DID_ENFORCE_VALUE_INLINE_OR_BODY=0 turns it off.
                    'ValueInlineOrBody', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_VALUE_INLINE_OR_BODY'), ...
                    ... Decided by Jess Haley, 2026-10-27 [quantity reference
                    ... type] (did-schema V_eta_go_forward_class_audit.md): #66
                    ... "is done when ... a wrongly shaped quantity fails
                    ... validation". ARMED BY DEFAULT, because the decision says
                    ... it fails. A value cell (a field whose type names a value
                    ... class, at any depth) carrying an undeclared field, or a
                    ... declared field of the wrong type, raises
                    ... did2:validation:quantityShape. The cost on a corpus is
                    ... NOT MEASURED: nothing read below a block field's own
                    ... type before. did2.build already refuses both shapes
                    ... (private/fillField.m), so a document it built does not
                    ... trip this. DID_ENFORCE_QUANTITY_SHAPE=0 turns it off.
                    'QuantityShape', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_QUANTITY_SHAPE'), ...
                    ... Decided by Jess Haley, 2026-10-27 [allowed units are
                    ... closed source_unit lists] and 2026-10-29 [allowed units
                    ... are source units] (did-schema
                    ... V_eta_go_forward_class_audit.md): a variable's
                    ... `unit_bindings` row is the closed list of units a source
                    ... may give its value in. ARMED BY DEFAULT since
                    ... [unit lists widened then armed] (Decided by Jess Haley,
                    ... 2026-11-01; docs/V2_PLAN.md L3: "add all of them [cm,
                    ... nm, angstrom, ns, us, frame, pixel] to the lists, then
                    ... switch the check on"): did-schema widened the lists
                    ... first (siblings first, CLAUDE.md sec. 3), so NDI-matlab's
                    ... Haley frames and pixels and DID-matlab's probe_geometry
                    ... and jLightsheetAxes units are admitted. image_stack can
                    ... still give any dimension_scale_units spelling. The cost
                    ... on a corpus is NOT MEASURED.
                    ... DID_ENFORCE_UNIT_BINDINGS=0 turns it off.
                    'UnitBindings', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_UNIT_BINDINGS'), ...
                    ... VH-Lab/DID-matlab#642: a relation's child and parent
                    ... (or relata) have entity types its did-schema
                    ... relation_bindings row allows (child_types /
                    ... parent_types, relatum_types). ARMED BY DEFAULT:
                    ... Decided by Jess Haley, 2026-12-15 [relation endpoints
                    ... checked on build] (did-schema
                    ... did_v2_go_forward_class_audit.md), on a measured cost
                    ... of 0 (2026-12-13 corpus census
                    ... did2.validate.relationEndpoints: 0 violating on every
                    ... corpus, DID-matlab runs 49097960983 and 49097963062).
                    ... The envFlagIsOff shape, as RequiredDependencies,
                    ... NonVacuousFields and TermRegistry: only an explicit
                    ... 0/false/no/off disarms it, a typo leaves it armed.
                    ... did2.convert leaves it as the caller set it, as it
                    ... leaves TermRegistry. Read only by
                    ... did2.build.checkRelationEndpoints.
                    ... DID_ENFORCE_RELATION_ENDPOINT_TYPES=0 turns it off.
                    'RelationEndpointTypes', ...
                        ~did2.schema.cache.envFlagIsOff('DID_ENFORCE_RELATION_ENDPOINT_TYPES'));
                if nargin == 1 && isequal(varargin{1}, '-reset')
                    out = state;
                    return;
                end
            end
            if nargin == 0
                out = state;
                return;
            end
            name = char(varargin{1});
            if ~isfield(state, name)
                error('did2:schema:unknownStrictMode', ...
                    ['"%s" is not an enforcement switch. Known switches: ' ...
                     '%s.'], name, strjoin(fieldnames(state)', ', '));
            end
            out = state.(name);
            if nargin >= 2
                state.(name) = logical(varargin{2});
            end
        end
    end

    methods (Static)
        function p = schemaSetTierPath(schemasDir, tier)
            % schemaSetTierPath - <schemasDir>/did_v2/<tier> when that folder
            %   exists, else <schemasDir>/V_eta/<tier>: the v2 set's two names
            %   ([schema set renamed did_v2], Jess Haley, 2026-10-25, step 1:
            %   accept both, prefer did_v2). The V_eta path is returned when
            %   neither exists, so a caller reports the name it looked for.
            %
            %   THE FLAT LAYOUT. [one folder, final classes only] (Decided by
            %   Jess Haley, 2026-10-29, did-schema
            %   V_eta_go_forward_class_audit.md): every v2 class moves into
            %   one folder, schemas/did_v2/*.json, with no stable/ or draft/
            %   tier, and the siblings read the flat layout first. A did_v2
            %   folder holding neither a stable/ nor a draft/ tier is that
            %   layout: every tier is the folder itself, so <schemasDir>/did_v2
            %   is returned. While did_v2 still has a tier, nothing changes.
            setDir = fullfile(schemasDir, 'did_v2');
            p = fullfile(setDir, tier);
            if isfolder(p)
                return;
            end
            if isfolder(setDir) && ~isfolder(fullfile(setDir, 'stable')) ...
                    && ~isfolder(fullfile(setDir, 'draft'))
                p = setDir;
                return;
            end
            p = fullfile(schemasDir, 'V_eta', tier);
        end

        function files = classFilesIn(setDir)
            % classFilesIn - class name -> schema file, for every class file
            %   under SETDIR at any depth.
            %
            %   [schema folders by family] (Decided by Jess Haley, 2026-10-30,
            %   did-schema V_eta_go_forward_class_audit.md): schemas/did_v2/
            %   holds class files only, in family subfolders (core classes at
            %   the top; value/, calculation/, data_body/, time_reference/,
            %   retiring/). Siblings first: both that layout and the tiers
            %   (stable/, draft/) and a flat assembled folder read here.
            %   Skipped: folders named `registry` or `generated`, hidden
            %   folders, and files that are not classes (isClassFileName).
            %   Class names are unique across the tree: a second file for one
            %   name is the error did2:schema:duplicateClass.
            files = containers.Map('KeyType', 'char', 'ValueType', 'char');
            if isempty(setDir) || ~isfolder(setDir)
                return;
            end
            here = dir(setDir);
            root = here(1).folder;
            entries = dir(fullfile(setDir, '**', '*.json'));
            for k = 1:numel(entries)
                if entries(k).isdir
                    continue;
                end
                [~, name] = fileparts(entries(k).name);
                if ~did2.schema.cache.isClassFileName(name)
                    continue;
                end
                below = did2.schema.cache.foldersBelow(entries(k).folder, root);
                if any(ismember(below, {'registry', 'generated'})) ...
                        || any(startsWith(below, '.'))
                    continue;
                end
                p = fullfile(entries(k).folder, entries(k).name);
                if files.isKey(name)
                    error('did2:schema:duplicateClass', ...
                        ['Class "%s" has two schema files: %s and %s. Class ' ...
                         'names are unique across the schema tree ([schema ' ...
                         'folders by family]).'], name, files(name), p);
                end
                files(name) = p;
            end
        end

        function tf = isClassFileName(name)
            % isClassFileName - is <name>.json a class file? Not a meta file
            %   (*_meta, ndi_reserved_keys), the set's index (index, topics),
            %   or a did-schema data file (did_v2_*, V_eta_*: the registers a
            %   flat CI folder may also hold). Mirrored by DID-matlab
            %   tools/assemble_schema_set.py is_class_name.
            name = char(name);
            tf = ~(endsWith(name, '_meta') ...
                || any(strcmp(name, {'index', 'topics', 'ndi_reserved_keys'})) ...
                || startsWith(name, 'did_v2_') || startsWith(name, 'V_eta_'));
        end

        function root = registrySearchRoot(schemaPath)
            % registrySearchRoot - the folder a registry is looked for under:
            %   the did-schema `schemas` folder when SCHEMAPATH is inside one
            %   (schemas/did_v2, or schemas/did_v2/<tier>), else SCHEMAPATH
            %   itself (a flat assembled folder, a test's temp copy).
            root = schemaPath;
            probe = regexprep(char(schemaPath), '[\\/]+$', '');
            for up = 0:2
                [parent, leaf] = fileparts(probe);
                if strcmp(leaf, 'schemas')
                    root = probe;
                    return;
                end
                if isempty(parent) || strcmp(parent, probe)
                    return;
                end
                probe = parent;
            end
        end

        function p = registryFileIn(schemaPath, fileName)
            % registryFileIn - the registry/meta file FILENAME, found by its
            %   basename at any depth under registrySearchRoot(SCHEMAPATH), or
            %   '' when there is none.
            %
            %   [schema folders by family] (Jess Haley, 2026-10-30): the
            %   non-class JSON leaves schemas/did_v2/ for schemas/registry/
            %   (authored) and schemas/generated/ (tool-written); the exact
            %   folders are not final, so the file is found by name, in either
            %   layout. A did_v2_* name is also looked up under its V_eta_*
            %   name ([markdown cleanup and rename] item 6), the new one first.
            %   Two files with one basename: did2:schema:duplicateRegistryFile.
            p = '';
            root = did2.schema.cache.registrySearchRoot(schemaPath);
            if isempty(root) || ~isfolder(root)
                return;
            end
            here = dir(root);
            rootAbs = here(1).folder;
            fileName = char(fileName);
            names = {fileName};
            if startsWith(fileName, 'did_v2_')
                names{end+1} = ['V_eta_' fileName(numel('did_v2_')+1:end)];
            end
            for n = 1:numel(names)
                hits = dir(fullfile(root, '**', names{n}));
                hits = hits(~[hits.isdir]);
                keep = true(1, numel(hits));
                for k = 1:numel(hits)
                    keep(k) = ~any(startsWith( ...
                        did2.schema.cache.foldersBelow(hits(k).folder, rootAbs), '.'));
                end
                hits = hits(keep);
                if numel(hits) > 1
                    error('did2:schema:duplicateRegistryFile', ...
                        ['%d files named %s under %s (%s). A registry is read ' ...
                         'by its basename, so the name must be unique ' ...
                         '([schema folders by family]).'], numel(hits), ...
                        names{n}, root, strjoin(arrayfun(@(h) fullfile(h.folder, h.name), ...
                        hits(:)', 'UniformOutput', false), ', '));
                end
                if isscalar(hits)
                    p = fullfile(hits.folder, hits.name);
                    return;
                end
            end
        end

        function parts = foldersBelow(folder, root)
            % foldersBelow - the folder names of FOLDER below ROOT (both as
            %   dir() reports them), so a hidden or excluded folder ABOVE the
            %   schema tree (a checkout under ~/.cache, say) excludes nothing.
            folder = char(folder);
            if startsWith(folder, root)
                folder = folder(numel(root)+1:end);
            end
            parts = strsplit(folder, {'/', '\'});
            parts = parts(~cellfun(@isempty, parts));
        end

        function names = registryFileNames()
            % registryFileNames - the registry/meta files the cache and its
            %   readers use, by basename (copySchemaSet copies these).
            names = {'CURIE_lookups_meta.json', 'term_registry_meta.json', ...
                'binding_registry_meta.json', 'class_disposition_meta.json', ...
                'quantity_list_meta.json', 'did_schema_meta.json', ...
                'ndi_reserved_keys.json'};
        end

        function n = copySchemaSet(src, dest)
            % copySchemaSet - copy the schema set read from SRC (any layout)
            %   FLAT into DEST: every class file (classFilesIn) and every
            %   registry file found (registryFileNames, registryFileIn). For a
            %   test that edits a copy of the loaded set; replaces
            %   copyfile(fullfile(src, '*.json'), dest), which reads only a
            %   flat folder. Returns the number of files copied.
            if ~isfolder(dest)
                mkdir(dest);
            end
            files = did2.schema.cache.classFilesIn(src);
            names = files.keys();
            for k = 1:numel(names)
                copyfile(files(names{k}), fullfile(dest, [names{k} '.json']));
            end
            n = numel(names);
            reg = did2.schema.cache.registryFileNames();
            for k = 1:numel(reg)
                p = did2.schema.cache.registryFileIn(src, reg{k});
                if ~isempty(p)
                    copyfile(p, fullfile(dest, reg{k}));
                    n = n + 1;
                end
            end
        end
    end

    methods (Static, Access = private)
        function p = defaultSchemaPath()
            envOverride = getenv('DID_SCHEMA_PATH');
            if ~isempty(envOverride)
                p = envOverride;
                return;
            end
            toolboxDir = did.toolboxdir();
            % did.toolboxdir() resolves to <DID-matlab>/src/did, so
            % three '..'s land at the *sibling* of DID-matlab where a
            % did-schema checkout typically lives. (The previous two
            % '..'s expected did-schema *inside* DID-matlab.)
            %
            % V_eta: did-schema #88 deleted schemas/V_alpha ..
            % V_zeta (OPEN_WORK #128), so V_eta is the only schema set left.
            % V_eta spreads its classes over stable/, draft/ and deprecated/;
            % this fallback reads stable/ only. The CI workflows copy all three
            % tiers into one directory and set DID_SCHEMA_PATH to it, which
            % wins over this default (above).
            % [schema set renamed did_v2] (Jess Haley, 2026-10-25), step 1:
            % accept both names, preferring did_v2 when present. On the flat
            % layout ([one folder, final classes only]) and the family layout
            % ([schema folders by family], 2026-10-30) schemaSetTierPath
            % returns schemas/did_v2 itself; its classes are read at any depth
            % (classFilesIn) and the registries from schemas/ (registryFileIn).
            p = did2.schema.cache.schemaSetTierPath( ...
                fullfile(toolboxDir, '..', '..', '..', 'did-schema', 'schemas'), 'stable');
        end

        function block = coerceBlock(block, fieldDefs)
            % coerceBlock - apply coerceField to every declared field present.
            %   Fields the block does not carry are left absent: adding one
            %   would invent a value, and `undeclaredField`/`mustBeNonEmpty`
            %   are the checks that own that question.
            for i = 1:numel(fieldDefs)
                fdef = fieldDefs{i};
                if ~isstruct(fdef) || ~isfield(fdef, 'name')
                    continue;
                end
                fname = char(fdef.name);
                if ~isfield(block, fname)
                    continue;
                end
                block.(fname) = did2.schema.cache.coerceField(block.(fname), fdef);
            end
        end

        function value = coerceField(value, fdef)
            % coerceField - restore one field to its declared shape.
            %   Only `structure` fields are touched. Numeric, char and
            %   boolean fields survive JSON with their type intact, so
            %   reaching into them would be scope this function has not
            %   earned.
            if ~isfield(fdef, 'type') || ~strcmp(char(fdef.type), 'structure')
                return;
            end
            subDefs = {};
            if isfield(fdef, 'fields') && ~isempty(fdef.fields)
                subDefs = did2.schema.cache.asCellOfDefs(fdef.fields);
            end
            subNames = cell(1, numel(subDefs));
            for i = 1:numel(subDefs)
                subNames{i} = char(subDefs{i}.name);
            end

            isScalarField = true;
            if isfield(fdef, 'mustBeScalar')
                isScalarField = logical(fdef.mustBeScalar);
            end

            if ~isScalarField
                value = did2.schema.cache.coerceStructArray(value, subNames);
            end
            if ~isstruct(value) || isempty(subDefs)
                return;
            end
            % Recurse. Element-wise assignment is safe because coercion
            % changes VALUES only -- it never adds or removes a field name --
            % so the array's field set cannot diverge between elements.
            for k = 1:numel(value)
                value(k) = did2.schema.cache.coerceBlock(value(k), subDefs);
            end
        end

        function paths = matrixPathsIn(fieldDefs, prefix)
            % matrixPathsIn - the `matrix` fields among FIELDDEFS, recursively,
            %   each as PREFIX followed by its field names.
            paths = {};
            % a list item's new-shape `numeric` (and a covariate's
            % `source_numeric`) is a `matrix` too ([one shape for measured
            % numbers], did2.schema.numericShapeFields)
            fieldDefs = did2.schema.numericShapeFields(fieldDefs);
            for i = 1:numel(fieldDefs)
                fdef = fieldDefs{i};
                if ~isstruct(fdef) || ~isfield(fdef, 'name') || ~isfield(fdef, 'type')
                    continue;
                end
                here = [prefix, {char(fdef.name)}];
                if strcmp(char(fdef.type), 'matrix')
                    paths{end+1} = here; %#ok<AGROW>
                elseif isfield(fdef, 'fields') && ~isempty(fdef.fields)
                    paths = [paths, did2.schema.cache.matrixPathsIn( ...
                        did2.schema.cache.asCellOfDefs(fdef.fields), here)]; %#ok<AGROW>
                end
            end
        end

        function value = coerceStructArray(value, subNames)
            % coerceStructArray - the two shapes jsondecode gets wrong.
            %
            %   1. EMPTY. `[]` for a field the schema says is an array of
            %      structs is zero structs, not zero doubles.
            %   2. RAGGED. A JSON array whose objects carry different keys
            %      decodes to a CELL of structs. Filling the missing keys
            %      with [] and concatenating restores the struct array --
            %      and `[]` is the right filler because that is exactly
            %      what an absent JSON key means here.
            if isstruct(value)
                return;
            end
            if iscell(value)
                value = did2.schema.cache.mergeStructCell(value, subNames);
                return;
            end
            if isempty(value)
                value = did2.schema.cache.emptyStructArray(subNames);
            end
            % A NON-EMPTY non-struct, non-cell value is left ALONE so the
            % validator still reports it. Coercing it would convert a real
            % type error into a silent reshape, which is the failure mode
            % this whole repair exists to remove.
        end

        function out = emptyStructArray(names)
            % emptyStructArray - 0x0 struct array carrying NAMES.
            if isempty(names)
                out = struct([]);
                return;
            end
            args = cell(1, 2 * numel(names));
            for i = 1:numel(names)
                args{2*i - 1} = names{i};
                args{2*i}     = {};
            end
            out = struct(args{:});
        end

        function out = mergeStructCell(c, subNames)
            % mergeStructCell - a cell of structs back into a struct array.
            keep = false(1, numel(c));
            for k = 1:numel(c)
                keep(k) = isstruct(c{k}) && isscalar(c{k});
            end
            if ~all(keep)
                % Not the ragged-object case -- leave it for the validator.
                out = c;
                return;
            end
            names = subNames;
            for k = 1:numel(c)
                fn = fieldnames(c{k})';
                for j = 1:numel(fn)
                    if ~any(strcmp(fn{j}, names))
                        names{end+1} = fn{j}; %#ok<AGROW>
                    end
                end
            end
            if isempty(names)
                out = did2.schema.cache.emptyStructArray({});
                return;
            end
            for k = 1:numel(c)
                for j = 1:numel(names)
                    if ~isfield(c{k}, names{j})
                        c{k}.(names{j}) = [];
                    end
                end
                c{k} = orderfields(c{k}, names);
            end
            out = [c{:}];
        end

        function defs = asCellOfDefs(raw)
            % asCellOfDefs - schema `fields` as a cell array of field defs.
            %   jsondecode gives a struct ARRAY when the entries share keys
            %   and a CELL when they do not -- the same variability this
            %   function exists to undo, one level up, in the schema files
            %   themselves.
            if iscell(raw)
                defs = raw(:)';
                return;
            end
            if isstruct(raw)
                defs = cell(1, numel(raw));
                for i = 1:numel(raw)
                    defs{i} = raw(i);
                end
                return;
            end
            defs = {};
        end

        function tf = envFlag(varName)
            % envFlag - true when VARNAME is set to an affirmative value.
            %   Anything unrecognised -- including unset -- is FALSE. A
            %   switch that arms itself on a typo is worse than one that
            %   stays off.
            % strcmpi, not lower()+strcmp: one call, and it does not build a
            % throwaway lowercased copy whose only purpose is the comparison.
            % (GitHub code scanning alert 169; the two are equivalent here
            % because every candidate below is already lower-case ASCII.)
            tf = any(strcmpi(strtrim(getenv(varName)), {'1', 'true', 'yes', 'on'}));
        end

        function tf = envFlagIsOff(varName)
            % envFlagIsOff - true ONLY when VARNAME is set to a negative value.
            %   Unset is FALSE, which is the whole point: this is the reader
            %   for a switch that is ARMED by default, so silence must mean
            %   "leave it armed".
            %
            %   NOT `~envFlag(...)`. That would disarm on unset, and on any
            %   typo -- exactly inverting envFlag's own stated rule ("a switch
            %   that arms itself on a typo is worse than one that stays off").
            %   For a default-on switch the same reasoning runs the other way:
            %   a switch that DISARMS itself on a typo is worse than one that
            %   stays on, because a disarmed gate is silent and a false
            %   quarantine is loud. So an unrecognised value leaves it armed.
            tf = any(strcmpi(strtrim(getenv(varName)), {'0', 'false', 'no', 'off'}));
        end

        function tf = edgeIsPopulated(body, name)
            % edgeIsPopulated - true when BODY carries a depends_on entry
            %   called NAME with a non-empty value.
            %
            %   Tolerant of all THREE key spellings the pipeline uses at
            %   different stages, because they genuinely all occur:
            %   buildBlankDocument seeds `document_id`, the raw v1 wire
            %   shape uses `value`, and some intermediate bodies carry the
            %   bare `id`. Checking only one would have this report an
            %   edge as empty because it was reading the wrong key -- the
            %   grep-that-could-not-match failure, in struct form.
            tf = false;
            if ~isfield(body, 'depends_on'); return; end
            deps = body.depends_on;
            if iscell(deps)
                items = deps(:)';
            elseif isstruct(deps)
                items = num2cell(deps(:)');
            else
                return;
            end
            for k = 1:numel(items)
                d = items{k};
                if ~isstruct(d) || ~isfield(d, 'name'); continue; end
                if ~strcmp(char(d.name), name); continue; end
                for key = {'value', 'document_id', 'id'}
                    if isfield(d, key{1}) && ~isempty(d.(key{1}))
                        tf = true;
                        return;
                    end
                end
            end
        end

        function tf = isStagedLabel(name)
            % isStagedLabel - is NAME a staged term label in the scope a
            % write has set (did2.schema.stagedScope)?
            tf = false;
            if isempty(name)
                return;
            end
            sc = did2.schema.stagedScope();
            tf = any(strcmp(sc.labels, strtrim(char(name))));
        end

        function tf = isStagedValue(node, name)
            % isStagedValue - is {NODE, NAME} a value a staged binding adds
            % to a fixed list, in the scope a write has set?
            tf = false;
            sc = did2.schema.stagedScope();
            for k = 1:numel(sc.values)
                v = sc.values{k};
                vn = strtrim(char(v.node));
                if (~isempty(node) && ~isempty(vn) && strcmpi(vn, strtrim(char(node)))) || ...
                        (isempty(node) && isempty(vn) && strcmp(strtrim(char(v.name)), strtrim(char(name))))
                    tf = true;
                    return;
                end
            end
        end

        function checkBinding(value, binding, qualifiedName, registry)
            % checkBinding - #32 (T8). Enforce what a `constraints.binding`
            %   ACTUALLY STATES, and nothing more.
            %
            %   REGISTRY (optional; [] = the shared cache's) is the parsed
            %   CURIE_lookups_meta.json. A member of an inline set is
            %   matched on its node by did2.schema.curieKey, so a prefix
            %   matches by key, spelling or synonym, ignoring case
            %   (DID-schema V_eta_prefix_spelling_plan.md, signed
            %   2026-10-19): `ncit:C175887` is a member of a set that lists
            %   `NCIT:C175887`.
            %
            %   T8 wants controlled vocabularies hard-validated: a value
            %   resolved against an admissible set through the binding
            %   registry. That validator does not exist and cannot be
            %   written here -- the admissible set for `variable` lives in
            %   NDIC.txt, which moved to VH-Lab/ndi-ontology-matlab
            %   (2c19bf24c). So MEMBERSHIP IN AN ONTOLOGY IS OUT OF SCOPE.
            %
            %   What a binding can state without any ontology loaded is:
            %     values     an inline admissible set, enumerated on the
            %                field itself -- membership IS checkable, the
            %                set is right there
            %     node_form  a lexical rule on the value's `node` slot;
            %                `curie` = must look like `prefix:local`
            %   and this function checks exactly those two. It does NOT
            %   check that a CURIE's prefix expands (that is
            %   check_binding_governance.py B8, schema-side) and it does
            %   NOT reach the registry.
            %
            %   THREE GATES, ALL OF WHICH MUST OPEN, so that a binding that
            %   says nothing checkable cannot reject anything:
            %     1. strictMode('BindingConformance') -- ARMED by default
            %        since 2026-12 (0 measured cost; see strictMode).
            %     2. strength == 'required'. `preferred` and `suggested`
            %        are advisory BY DEFINITION; a validator that rejected
            %        them would make the word meaningless.
            %     3. the binding names something checkable. A binding of
            %        {strength: required} alone, or one whose only content
            %        is `keyed_by` or `term_set`, has nothing behind it --
            %        check_binding_governance.py B9 counts exactly these --
            %        so it returns rather than inventing a rule.
            %
            %   THREE DISTINCT ERROR IDS, for the same reason #38 got its
            %   own: a corpus quarantine histogram has to stay legible, and
            %   "the value is absent" and "the value is present but not
            %   shaped like a term reference" are different repairs.
            %     did2:validation:bindingValueMissing    nothing there
            %     did2:validation:bindingNodeMalformed   node is not a CURIE
            %                                            (an EMPTY node is
            %                                            malformed, not
            %                                            missing, when a name
            %                                            is present -- the
            %                                            document said
            %                                            something, it just
            %                                            did not say anything
            %                                            resolvable)
            %     did2:validation:bindingValueNotInSet   not in `values`
            %
            %   Called for a block's own field (validateConstraints) and for
            %   every bound field nested inside one (validateNestedBindings).
            %   See testBindingConformance.m.
            if nargin < 4
                registry = [];
            end
            if ~did2.schema.cache.strictMode('BindingConformance')
                return;
            end
            if ~isstruct(binding) || ~isscalar(binding)
                return;
            end
            strength = '';
            if isfield(binding, 'strength') && ~isempty(binding.strength) ...
                    && (ischar(binding.strength) || isstring(binding.strength))
                strength = char(binding.strength);
            end
            if ~strcmp(strength, 'required')
                return;
            end

            hasSet = isfield(binding, 'values') && ~isempty(binding.values);
            hasForm = false;
            if isfield(binding, 'node_form') && ~isempty(binding.node_form) ...
                    && (ischar(binding.node_form) || isstring(binding.node_form))
                % Only `curie` is defined. An unknown node_form is
                % TOLERATED rather than treated as a failure: a schema
                % written by newer tooling must not make old code reject
                % documents it does not understand.
                hasForm = strcmpi(char(binding.node_form), 'curie');
            end
            if ~(hasSet || hasForm)
                return;
            end

            [terms, readable] = did2.schema.cache.bindingTerms(value);
            if ~readable
                % A binding on a shape this function cannot read as a term
                % reference (numeric, arbitrary struct). Tolerated, exactly
                % as validateTypeShape tolerates an unknown type: the
                % mismatch is a schema defect, and reporting it as a
                % binding violation would put it in the wrong histogram row.
                return;
            end
            if isempty(terms)
                error('did2:validation:bindingValueMissing', ...
                    ['Field "%s" carries a required binding and has no ' ...
                     'value at all.'], qualifiedName);
            end

            memberNodes = {};
            memberNames = {};
            memberKeys = {};
            if hasSet
                [memberNodes, memberNames] = ...
                    did2.schema.cache.bindingMembers(binding.values);
                if any(~cellfun(@isempty, memberNodes))
                    index = did2.schema.curiePrefixIndex(registry);
                    memberKeys = cellfun(@(n) did2.schema.curieKey(n, index), ...
                        memberNodes, 'UniformOutput', false);
                end
            end

            for k = 1:numel(terms)
                node = strtrim(terms(k).node);
                name = strtrim(terms(k).name);
                if isempty(node) && isempty(name)
                    error('did2:validation:bindingValueMissing', ...
                        ['Field "%s" carries a required binding and its ' ...
                         'value is blank.'], qualifiedName);
                end
                if hasForm && ~did2.schema.cache.isCurieToken(node) ...
                        && ~(isempty(node) && did2.schema.cache.isStagedLabel(name))
                    % a staged term ({node: "", name: <label>}) passes while
                    % a write stages it (did2.schema.stagedScope; [any field
                    % can take a suggested term], Jess Haley, 2026-12-21)
                    error('did2:validation:bindingNodeMalformed', ...
                        ['Field "%s" is bound with node_form "curie", so ' ...
                         'its `node` must be a CURIE (prefix:local); got ' ...
                         '"%s" (name "%s").'], qualifiedName, node, name);
                end
                if hasSet
                    inSet = false;
                    if ~isempty(node)
                        inSet = any(strcmp(node, memberNodes));
                        if ~inSet && ~isempty(memberKeys)
                            inSet = any(strcmp( ...
                                did2.schema.curieKey(node, index), memberKeys));
                        end
                    end
                    if ~inSet && ~isempty(name)
                        inSet = any(strcmp(name, memberNames));
                    end
                    if ~inSet
                        % a value a staged binding adds to the list, while a
                        % write stages it ([adding a value to a fixed list is
                        % a widening], Jess Haley, 2026-12-21)
                        inSet = did2.schema.cache.isStagedValue(node, name);
                    end
                    if ~inSet
                        error('did2:validation:bindingValueNotInSet', ...
                            ['Field "%s" value (node "%s", name "%s") is ' ...
                             'not a member of the %d-member admissible ' ...
                             'set the binding declares.'], ...
                            qualifiedName, node, name, numel(memberNames));
                    end
                end
            end
        end

        function [terms, readable] = bindingTerms(value)
            % bindingTerms - read a field value as zero or more
            %   {node, name} term references.
            %
            %   READABLE is returned separately from an empty TERMS so that
            %   "this value holds no term" and "this function cannot read
            %   this shape" stay distinguishable -- collapsing them would
            %   let an unreadable value be reported as a missing one, which
            %   is the reassuring direction.
            %
            %   Both wire shapes occur in V_eta: an `ontology_term` field is
            %   a struct with node/name, while `epoch_bounded_reference`'s
            %   bound `epoch_clock` is plain char. A char value has no node,
            %   so its whole content is read as the NAME.
            terms = struct('node', {}, 'name', {});
            readable = false;
            if isstruct(value)
                if ~isfield(value, 'node') && ~isfield(value, 'name')
                    return;
                end
                readable = true;
                for k = 1:numel(value)
                    terms(end + 1) = struct( ...
                        'node', did2.schema.cache.charOf(value(k), 'node'), ...
                        'name', did2.schema.cache.charOf(value(k), 'name')); %#ok<AGROW>
                end
            elseif ischar(value) || isstring(value)
                readable = true;
                items = cellstr(string(value));
                for k = 1:numel(items)
                    terms(end + 1) = struct('node', '', 'name', items{k}); %#ok<AGROW>
                end
            elseif iscell(value)
                if ~all(cellfun(@(c) ischar(c) || isstring(c), value(:)))
                    return;
                end
                readable = true;
                for k = 1:numel(value)
                    terms(end + 1) = struct('node', '', ...
                        'name', char(string(value{k}))); %#ok<AGROW>
                end
            elseif isnumeric(value) && isempty(value)
                % jsondecode renders JSON `[]` -- and every blank_value
                % spelled that way -- as an empty double. That IS a value
                % slot with nothing in it, so it is readable and empty.
                readable = true;
            end
        end

        function [nodes, names] = bindingMembers(values)
            % bindingMembers - normalise a binding's `values` list to two
            %   cellstrs. A member is either a {node, name} NodeRef or a
            %   bare string; BOTH occur in V_eta today
            %   (check_binding_governance.py B4 counts the three fields
            %   where the shape disagrees with the field's declared type),
            %   so a reader that assumed one of them would silently pass
            %   every value of the other.
            nodes = {};
            names = {};
            if isstruct(values)
                for k = 1:numel(values)
                    nodes{end + 1} = did2.schema.cache.charOf(values(k), 'node'); %#ok<AGROW>
                    names{end + 1} = did2.schema.cache.charOf(values(k), 'name'); %#ok<AGROW>
                end
            elseif iscell(values)
                for k = 1:numel(values)
                    v = values{k};
                    if isstruct(v) && isscalar(v)
                        nodes{end + 1} = did2.schema.cache.charOf(v, 'node'); %#ok<AGROW>
                        names{end + 1} = did2.schema.cache.charOf(v, 'name'); %#ok<AGROW>
                    elseif ischar(v) || isstring(v)
                        nodes{end + 1} = ''; %#ok<AGROW>
                        names{end + 1} = char(string(v)); %#ok<AGROW>
                    end
                end
            elseif ischar(values) || isstring(values)
                items = cellstr(string(values));
                for k = 1:numel(items)
                    nodes{end + 1} = ''; %#ok<AGROW>
                    names{end + 1} = items{k}; %#ok<AGROW>
                end
            end
        end

        function s = charOf(st, fieldName)
            % charOf - a struct field as trimmed char, '' when absent.
            s = '';
            if isstruct(st) && isscalar(st) && isfield(st, fieldName)
                v = st.(fieldName);
                if ischar(v) || (isstring(v) && isscalar(v))
                    s = strtrim(char(v));
                end
            end
        end

        function tf = isCurieToken(s)
            % isCurieToken - true when S looks like `prefix:local`.
            %
            %   THIS PATTERN IS SHARED WITH DID-schema. It is character for
            %   character the CURIE_PATTERN literal in
            %   tools/check_binding_governance.py, because `node_form:
            %   curie` is DECLARED there and ENFORCED here, and one grammar
            %   implemented twice is how `did_clocktype` came to mean two
            %   different things in two files. DID-schema
            %   tests/test_binding_governance.py
            %   ::test_the_curie_grammar_is_identical_in_cache_m reads this
            %   line out of this file and fails if the two drift.
            %
            %   Deliberately loose on the local part: OBO uses digits
            %   (UBERON:0000955), OWL-Time uses camelCase names
            %   (time:intervalDuring). It says NOTHING about whether the
            %   prefix expands -- that is a separate, schema-side check.
            pattern = '^[A-Za-z][A-Za-z0-9_.\-]*:[A-Za-z0-9_][A-Za-z0-9_.\-]*$';
            tf = false;
            if ischar(s) || (isstring(s) && isscalar(s))
                tf = ~isempty(regexp(char(s), pattern, 'once'));
            end
        end

        function ts = currentUTCTimestamp()
            dt = datetime('now', 'TimeZone', 'UTC');
            dt.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''';
            ts = char(string(dt));
        end

        function len = stringLength(value)
            if isstring(value)
                len = strlength(value);
                if numel(len) > 1
                    len = max(len);
                end
            elseif ischar(value)
                len = numel(value);
            else
                len = 0;
            end
        end

        function name = columnNameFor(path)
            % columnNameFor - canonical SQLite generated-column name for a
            %   class-qualified dot-path. 'base.session_id' ->
            %   'q_base_session_id'; 'demoA.value' -> 'q_demoa_value'.
            %   Always lowercase so the convention round-trips cleanly
            %   through `pragma_table_info` (which reports column names
            %   in the case SQLite parses them) regardless of how the
            %   class names happen to be spelled in the v2 schema
            %   files.
            name = ['q_' lower(strrep(path, '.', '_'))];
        end

        function aff = affinityFor(fieldType)
            % affinityFor - SQLite type affinity for a v2 scalar type.
            switch fieldType
                case {'char', 'did_uid', 'timestamp', 'date', 'string'}
                    aff = 'TEXT';
                case {'boolean', 'integer'}
                    aff = 'INTEGER';
                case {'double', 'matrix'}
                    aff = 'REAL';
                case 'number_or_text'
                    aff = '';  % none: a number stays a number and text stays text
                otherwise
                    aff = '';  % no declared affinity for unknown types
            end
        end
    end

    methods (Access = private)
        function [out, changed] = expandValueReferences(obj, raw, ownerClass)
            % expandValueReferences - a `fields` list with every field that
            %   names a value class, and declares no `fields`, given that
            %   class's `value` cell ([quantity reference type], Jess Haley,
            %   2026-10-27). Descends into fields that declare sub-fields.
            %   CHANGED is false, and OUT is RAW untouched, when nothing was
            %   expanded, so a schema with no reference reads exactly as
            %   before. A class's own reference to itself (voltage.value is
            %   type `voltage`) is never expanded.
            %
            %   A CHOICE OF LEAVES ([a field may be typed as one of two value
            %   leaves], Jess Haley, 2026-12-03; did-schema #306): a `type`
            %   that is a LIST of value classes (["time", "datetime"], JSON
            %   Schema's own spelling of a union) takes every listed class's
            %   `value` cell, told apart by which leaf's tag slot is present
            %   (expandLeafChoice). A `type` that is one name reads exactly as
            %   before.
            out = raw;
            changed = false;
            defs = obj.toCellArray(raw);
            for k = 1:numel(defs)
                d = defs{k};
                if ~isstruct(d) || ~isscalar(d) || ~isfield(d, 'type')
                    continue;
                end
                if isfield(d, 'fields') && ~isempty(d.fields)
                    [subs, subChanged] = obj.expandValueReferences(d.fields, ownerClass);
                    if subChanged
                        d.fields = subs;
                        defs{k} = d;
                        changed = true;
                    end
                    continue;
                end
                if iscell(d.type) || (isstring(d.type) && ~isscalar(d.type))
                    defs{k} = obj.expandLeafChoice(d, ownerClass);
                    changed = true;
                    continue;
                end
                typeName = char(d.type);
                if strcmp(typeName, ownerClass) || ~obj.namesValueClass(typeName)
                    continue;
                end
                cellDef = obj.valueCellDef(typeName);
                if isempty(cellDef) || ~isfield(cellDef, 'fields') || isempty(cellDef.fields)
                    continue;   % a leaf-valued class (logical) has no cell to expand
                end
                d.fields = cellDef.fields;
                defs{k} = d;
                changed = true;
            end
            if changed
                out = defs;
            end
        end

        function d = expandLeafChoice(obj, d, ownerClass)
            % expandLeafChoice - a field whose `type` is a list of value
            %   classes, given the union of their `value` cells ([a field may
            %   be typed as one of two value leaves], Jess Haley, 2026-12-03).
            %
            %   D.fields becomes every listed leaf's cell fields, in list
            %   order, each name once: a name two leaves both declare must be
            %   declared identically but for its `documentation` (approximate,
            %   tolerance: each leaf words them for itself), or the schema is
            %   refused (did2:schema:leafChoice). The first leaf's wording is
            %   kept. D.leaf_choice records,
            %   per leaf, its `leaf` name, its `tag` (the slot that says a
            %   cell is that leaf: its first `canonical` field, else the
            %   first field its cell requires, else its first field) and the
            %   `fields` it declares. D.type becomes `structure`, so every
            %   reader that does not know the choice sees an ordinary
            %   composite; validateQuantityCells and did2.build (fillField)
            %   judge a cell as the one leaf whose tag it carries.
            leaves = reshape(cellstr(d.type), 1, []);
            fieldName = '';
            if isfield(d, 'name'); fieldName = char(d.name); end
            where = sprintf('%s.%s', ownerClass, fieldName);
            if numel(leaves) < 2 || numel(unique(leaves)) ~= numel(leaves)
                error('did2:schema:leafChoice', ...
                    '%s: a list `type` names two or more different value classes; got [%s].', ...
                    where, strjoin(leaves, ', '));
            end
            merged = {};
            mergedNames = {};
            choice = struct('leaf', {}, 'tag', {}, 'fields', {});
            for j = 1:numel(leaves)
                leaf = leaves{j};
                if ~obj.namesValueClass(leaf)
                    error('did2:schema:leafChoice', ...
                        '%s: "%s" in its `type` is not a value class.', where, leaf);
                end
                cellDef = obj.valueCellDef(leaf);
                subs = {};
                if ~isempty(cellDef) && isfield(cellDef, 'fields')
                    subs = obj.toCellArray(cellDef.fields);
                end
                if isempty(subs)
                    error('did2:schema:leafChoice', ...
                        '%s: "%s" has no value cell, so no slot tells it apart.', where, leaf);
                end
                names = cell(1, numel(subs));
                for i = 1:numel(subs)
                    names{i} = char(subs{i}.name);
                    at = find(strcmp(mergedNames, names{i}), 1);
                    if isempty(at)
                        merged{end+1} = subs{i}; %#ok<AGROW>
                        mergedNames{end+1} = names{i}; %#ok<AGROW>
                    elseif ~isequaln(obj.withoutDocumentation(merged{at}), ...
                            obj.withoutDocumentation(subs{i}))
                        error('did2:schema:leafChoice', ...
                            ['%s: "%s" is declared differently by the leaves it ' ...
                             'chooses between, so the cell has no one shape.'], ...
                            where, names{i});
                    end
                end
                choice(end+1) = struct('leaf', leaf, 'tag', obj.leafTag(leaf, subs), ...
                    'fields', {names}); %#ok<AGROW>
            end
            tags = {choice.tag};
            if numel(unique(tags)) ~= numel(tags) ...
                    || any(arrayfun(@(c) any(ismember(setdiff(tags, {c.tag}), c.fields)), choice))
                error('did2:schema:leafChoice', ...
                    ['%s: the leaves [%s] cannot be told apart: a tag slot (%s) is ' ...
                     'declared by more than one of them.'], where, strjoin(leaves, ', '), ...
                    strjoin(tags, ', '));
            end
            d.fields = merged;
            d.leaf_choice = choice;
            d.type = 'structure';
        end

        function d = withoutDocumentation(obj, d)
            % withoutDocumentation - field declaration D with every
            %   `documentation` removed, at every depth of its `fields`
            if isfield(d, 'documentation'); d = rmfield(d, 'documentation'); end
            if isfield(d, 'fields') && ~isempty(d.fields)
                subs = obj.toCellArray(d.fields);
                for i = 1:numel(subs)
                    subs{i} = obj.withoutDocumentation(subs{i});
                end
                d.fields = subs;
            end
        end

        function tf = holdsOnlyBlanks(obj, el, subs)
            % holdsOnlyBlanks - true when every field of the struct EL is
            %   empty or its declaration's blank_value (a sub-struct judged
            %   the same way against its own sub-fields)
            tf = true;
            for f = reshape(fieldnames(el), 1, [])
                v = el.(f{1});
                if isempty(v); continue; end
                d = [];
                for i = 1:numel(subs)
                    if strcmp(char(subs{i}.name), f{1}); d = subs{i}; break; end
                end
                if isempty(d); tf = false; return; end
                if isstruct(v) && isscalar(v) && isfield(d, 'fields') && ~isempty(d.fields)
                    if ~obj.holdsOnlyBlanks(v, obj.toCellArray(d.fields)); tf = false; return; end
                elseif ~(isfield(d, 'blank_value') && isequaln(v, d.blank_value))
                    tf = false;
                    return;
                end
            end
        end

        function tag = leafTag(obj, leaf, subs)
            % leafTag - the slot that says a cell is LEAF: its first
            %   `canonical` field (time: seconds), else the first field its
            %   cell requires (datetime: datetime), else its first field.
            canon = did2.schema.classCanonical(leaf, obj);
            if ~isempty(canon)
                tag = char(canon{1});
                return;
            end
            for i = 1:numel(subs)
                if isfield(subs{i}, 'mustBeNonEmpty') && isequal(subs{i}.mustBeNonEmpty, true)
                    tag = char(subs{i}.name);
                    return;
                end
            end
            tag = char(subs{1}.name);
        end

        function validateLeafChoice(obj, value, fieldDef, path, excused)
            % validateLeafChoice - raise did2:validation:leafChoice unless
            %   every element of VALUE carries exactly one leaf's tag slot
            %   and only fields that leaf declares; then judge it as that
            %   leaf's value cell (validateQuantityCells, strict) ([a field
            %   may be typed as one of two value leaves], Jess Haley,
            %   2026-12-03).
            if isstruct(value)
                elems = num2cell(reshape(value, 1, []));
            elseif iscell(value)
                elems = reshape(value, 1, []);
            else
                error('did2:validation:leafChoice', ...
                    '"%s" is one of [%s] and must be a struct, got %s.', path, ...
                    strjoin({fieldDef.leaf_choice.leaf}, ', '), class(value));
            end
            choice = fieldDef.leaf_choice;
            subs = obj.toCellArray(fieldDef.fields);
            subNames = cellfun(@(x) char(x.name), subs, 'UniformOutput', false);
            for e = 1:numel(elems)
                el = elems{e};
                elPath = path;
                if numel(elems) > 1; elPath = sprintf('%s(%d)', path, e); end
                if ~isstruct(el) || ~isscalar(el)
                    error('did2:validation:leafChoice', ...
                        '"%s" is one of [%s] and must be a struct, got %s.', elPath, ...
                        strjoin({choice.leaf}, ', '), class(el));
                end
                if isempty(fieldnames(el)); continue; end
                has = arrayfun(@(c) isfield(el, c.tag) && ~isempty(el.(c.tag)), choice);
                if ~any(has) && obj.holdsOnlyBlanks(el, subs)
                    continue;   % an absent value (buildBlankDocument's blanks): not judged
                end
                if nnz(has) ~= 1
                    error('did2:validation:leafChoice', ...
                        ['"%s" must carry exactly one of the slots [%s] (one per ' ...
                         'leaf: [%s]); it carries %d.'], elPath, strjoin({choice.tag}, ', '), ...
                        strjoin({choice.leaf}, ', '), nnz(has));
                end
                c = choice(has);
                extra = setdiff(fieldnames(el), c.fields, 'stable');
                if ~isempty(extra)
                    error('did2:validation:leafChoice', ...
                        ['"%s" is a %s (its `%s` is present) and carries field(s) %s ' ...
                         'a %s does not declare.'], elPath, c.leaf, c.tag, ...
                        strjoin(strcat('"', reshape(extra, 1, []), '"'), ', '), c.leaf);
                end
                leafDef = struct('name', fieldDef.name, 'type', c.leaf, ...
                    'fields', {subs(ismember(subNames, c.fields))});
                obj.validateQuantityCells(el, leafDef, elPath, true, excused);
            end
        end

        function def = valueCellDef(obj, className)
            % valueCellDef - the `value` field CLASSNAME declares itself (its
            %   value cell), or [] when it declares none.
            def = [];
            own = obj.ownFields(className);
            for k = 1:numel(own)
                % the cell named for its kind ([a quantity cell is named for
                % its kind], Jess Haley, 2026-12-02), else the role field
                if isstruct(own{k}) && isfield(own{k}, 'name') ...
                        && strcmp(char(own{k}.name), className)
                    def = own{k};
                    break;
                end
            end
            if isempty(def)
                for k = 1:numel(own)
                    if isstruct(own{k}) && isfield(own{k}, 'name') ...
                            && strcmp(char(own{k}.name), 'value')
                        def = own{k};
                        break;
                    end
                end
            end
            % a copy embedded elsewhere (a dose's `mass`) is one reading, not
            % the statement's series: its slots lose the kind-cell mark
            % (getClass, markKindCell)
            if ~isempty(def) && isfield(def, 'fields') && ~isempty(def.fields)
                subs = did2.schema.cache.asCellOfDefs(def.fields);
                marked = cellfun(@(d) isstruct(d) && isfield(d, 'kind_cell_slot'), subs);
                if any(marked)
                    for j = find(marked)
                        subs{j} = rmfield(subs{j}, 'kind_cell_slot');
                    end
                    def.fields = subs;
                end
            end
        end

        function validateQuantityCells(obj, value, fieldDef, path, inCell, excused)
            % validateQuantityCells - raise did2:validation:quantityShape on a
            %   value cell that is wrongly shaped ([quantity reference type],
            %   Jess Haley, 2026-10-27).
            %
            %   A field whose `type` names a value class (namesValueClass) is a
            %   cell, and so is every composite inside one (source_unit's
            %   {node, name}, tolerance's {minus, plus}). In a cell:
            %     - each element is a struct;
            %     - it carries no field its class does not declare;
            %     - a present leaf is of its declared type, and single where
            %       the schema says mustBeScalar.
            %   Outside a cell, a `structure` with declared sub-fields is only
            %   walked through, to reach the cells inside it; its own keys are
            %   not judged here (the strict-fields check covers block fields,
            %   and the decision is about quantities).
            %
            %   An absent value ([] / '' / a struct with no fields) is not
            %   judged: whether it may be absent is mustBeNonEmpty's question.
            %
            %   THE CANONICAL ([canonical absent only as needs info], Decided
            %   by Jess Haley, 2026-10-30, did-schema
            %   V_eta_go_forward_class_audit.md: "every quantity holds
            %   exactly one canonical value; it may be absent only when the
            %   document's `needs_info` names it"; since [gap accepted when the
            %   report lists it], 2026-11-01, the run's migration report lists
            %   it instead). A cell of a value class with a `source_unit`
            %   and one or more canonical slots (the slots other than
            %   source_unit, source_value, approximate and tolerance; a
            %   concentration has several: molar, grams_per_liter, ...,
            %   osmolar) that states a source_value (a number, finite or
            %   not) but no canonical (none of its canonical slots) is
            %   refused, unless EXCUSED (the paths the migration report lists
            %   as gaps) names a field under the cell (its canonical:
            %   'length.value.meters'), or, for an element of a value array,
            %   a field under the array's own path with no index ([waveform
            %   unit gap once], Jess Haley, 2026-11-03: "a value with no
            %   stated unit is one gap in the migration report, however many
            %   samples it holds"). This covers a cell stating a unit and a
            %   finite number, a cell with NO unit (neuron_extracellular's
            %   mean waveform, jMeasurementFold, a probe_geometry with no
            %   unit: jQuantity names the gap) and a cell whose number is NOT
            %   FINITE (T14: missing is not a value). An entry naming the
            %   cell itself never gets here: the cell is given, and
            %   did2.schema.reportedGaps refuses a gap for a field the
            %   document gives (badGap, [missing facts are needs info]). A
            %   canonical holding NaN is present here.
            %   A cell of SEVERAL canonical slots is checked the same way
            %   since [bath concentration prefixes convert to molar] (Jess
            %   Haley, 2026-11-12): resolveDeferredBaths writes a bath
            %   concentration in a prefixed molar unit (mM) with its `molar`,
            %   carries one whose unit it cannot read (carry-155), and writes
            %   an osmolarity with its `osmolar` or lists the gap. A gap for
            %   such a cell names '<cell>.canonical' (jDoseBodies: nothing
            %   says which slot) or the slot itself; either is a field under
            %   the cell. Whether a cell fills MORE than one slot is not
            %   checked here.
            %   A FIT COEFFICIENT'S STATISTICS ([a value carries its
            %   statistics], Decided by Jess Haley, 2026-12-27: "Fit
            %   coefficients take the same `statistics`";
            %   Waltham-Data-Science/did-schema#663). A list entry outside a
            %   cell whose declaration declares `statistics` (a coefficient
            %   of model_fit, of a named tuning calculator's fit entry, of
            %   polynomial) has them checked by
            %   did2.schema.entryStatisticsProblems, the rules of a cell's
            %   statistics; such a structure is walked down to it
            %   (holdsEntryStatistics). The entry's own other fields are not
            %   judged here, as before.
            %   NOT CHECKED HERE:
            %     - a cell stating a unit and no number at all.
            %   Nor which units a cell admits ([allowed units are closed
            %   source_unit lists]): that is the binding check's.
            if nargin < 6
                excused = {};
            end
            subs = {};
            if isfield(fieldDef, 'fields') && ~isempty(fieldDef.fields)
                subs = obj.toCellArray(fieldDef.fields);
            end
            if isempty(subs) || isempty(value) ...
                    || (isstruct(value) && isempty(fieldnames(value)))
                return;
            end
            if isfield(fieldDef, 'leaf_choice') && ~isempty(fieldDef.leaf_choice)
                % [a field may be typed as one of two value leaves] (Jess
                % Haley, 2026-12-03): judged as the leaf whose tag it carries
                obj.validateLeafChoice(value, fieldDef, path, excused);
                return;
            end
            typeName = '';
            if isfield(fieldDef, 'type')
                typeName = char(fieldDef.type);
            end
            strict = inCell || obj.namesValueClass(typeName);
            if ~strict && ~obj.holdsValueCell(subs) && ~obj.holdsEntryStatistics(subs)
                % nothing below this structure is a value cell, nor a list
                % entry with `statistics` (a fit coefficient's)
                return;
            end
            % [one shape for measured numbers] (Jess Haley, 2026-11-17,
            % did-schema did_v2_numeric_shape_plan.md), step 1: a value cell
            % is read in either shape -- `source_value` or `source_numeric`;
            % a series as cells of one number each, or as ONE cell whose
            % canonical field and source_numeric are arrays. The new fields are
            % declared by did2.schema.numericShapeFields, not by the schema
            % JSON (which still describes the old shape until step 3).
            parentName = '';
            if isfield(fieldDef, 'name'); parentName = char(fieldDef.name); end
            % once did-schema removes the old source_value from the value
            % cells (section 9 step 4, did-schema#346), a cell is recognised
            % by its source_numeric or by its class's `canonical` list
            canonNames = {};
            if obj.namesValueClass(typeName)
                canonNames = did2.schema.classCanonical(typeName, obj);
            end
            [subs, shapeKind] = did2.schema.numericShapeFields(subs, parentName, canonNames);
            if isstruct(value)
                elems = num2cell(reshape(value, 1, []));
            elseif iscell(value)
                elems = reshape(value, 1, []);
            elseif strict
                error('did2:validation:quantityShape', ...
                    ['"%s" is a %s value cell and must be a struct, got ' ...
                     '%s.'], path, typeName, class(value));
            else
                return;
            end
            names = cellfun(@(d) char(d.name), subs, 'UniformOutput', false);
            for e = 1:numel(elems)
                el = elems{e};
                if numel(elems) > 1
                    elPath = sprintf('%s(%d)', path, e);
                else
                    elPath = path;
                end
                if ~isstruct(el) || ~isscalar(el)
                    if strict
                        error('did2:validation:quantityShape', ...
                            ['"%s" is a %s value cell and must be a struct, ' ...
                             'got %s.'], elPath, typeName, class(el));
                    end
                    continue;
                end
                if strict
                    obj.missingCanonical(el, names, elPath, typeName, excused);
                    extra = setdiff(fieldnames(el), names, 'stable');
                    if ~isempty(extra)
                        error('did2:validation:quantityShape', ...
                            ['"%s" is a %s value cell and carries field(s) ' ...
                             '%s its class does not declare. Declared: %s.'], ...
                            elPath, typeName, ...
                            strjoin(strcat('"', reshape(extra, 1, []), '"'), ', '), ...
                            strjoin(names, ', '));
                    end
                end
                for j = 1:numel(subs)
                    subDef = subs{j};
                    name = names{j};
                    if ~isfield(el, name)
                        continue;
                    end
                    v = el.(name);
                    subPath = [elPath '.' name];
                    if isfield(subDef, 'fields') && ~isempty(subDef.fields)
                        obj.validateQuantityCells(v, subDef, subPath, strict, excused);
                        continue;
                    end
                    if ~strict || isempty(v)
                        continue;
                    end
                    subType = char(subDef.type);
                    subList = isfield(subDef, 'mustBeScalar') && ~logical(subDef.mustBeScalar);
                    try
                        obj.validateTypeShape(v, subType, subPath, subList);
                    catch err
                        error('did2:validation:quantityShape', ...
                            '%s (in a %s value cell)', err.message, typeName);
                    end
                    if isfield(subDef, 'mustBeScalar') && logical(subDef.mustBeScalar) ...
                            && (any(strcmp(subType, {'double', 'integer', 'boolean'})) ...
                                || (strcmp(subType, 'number_or_text') && isnumeric(v))) ...
                            && ~isscalar(v)
                        error('did2:validation:quantityShape', ...
                            ['"%s" must be a single value (in a %s value ' ...
                             'cell), got %d.'], subPath, typeName, numel(v));
                    end
                end
                if strict && any(strcmp(shapeKind, {'cell', 'count'}))
                    % a count's series too ([a series of counts is one
                    % block], Jess Haley, 2026-12-16)
                    obj.seriesShape(el, subs, elPath, typeName, numel(elems));
                end
                if strict && any(isfield(el, {'aggregate', 'statistics'}))
                    % [a value carries its statistics] (Decided by Jess
                    % Haley, 2026-12-27, did-schema
                    % did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#745):
                    % one aggregate term; each statistics entry one value
                    % form, numeric or count, one number per position. Only
                    % a cell whose class declares the fields gets here with
                    % them: an undeclared field is refused above. SUBS, the
                    % cell's declaration, says whether a statistics entry
                    % declares `conditions` ([a confidence interval is two
                    % entries], Jess Haley, 2026-12-29; VH-Lab/DID-matlab#770);
                    % where it does not, an entry's `conditions` is refused
                    % above as any undeclared field
                    problems = did2.schema.statisticsProblems(el, ...
                        did2.schema.cache.readingsOf(el, subs, canonNames, shapeKind), ...
                        elPath, excused, subs);
                    if ~isempty(problems)
                        error('did2:validation:quantityShape', '%s (in a %s value cell)', ...
                            strjoin(problems, ' '), typeName);
                    end
                end
                if ~strict && any(strcmp(names, 'statistics')) && isfield(el, 'statistics')
                    % a list entry outside a value cell that carries its own
                    % number and `statistics`: a fit coefficient
                    % (model_fit.coefficients(k), the six named tuning
                    % calculators' fit entries, polynomial.coefficients(k)).
                    % [a value carries its statistics] (Decided by Jess
                    % Haley, 2026-12-27, did-schema
                    % did_v2_go_forward_class_audit.md: "Fit coefficients
                    % take the same `statistics`"): checked by the rules a
                    % value cell's are, with the entry's declaration (SUBS),
                    % so a statistic's `conditions` are checked where
                    % declared (Waltham-Data-Science/did-schema#663). Under
                    % QuantityShape, as a value cell's statistics are.
                    problems = did2.schema.entryStatisticsProblems(el, subs, elPath, excused);
                    if ~isempty(problems)
                        error('did2:validation:quantityShape', '%s (in a fit coefficient)', ...
                            strjoin(problems, ' '));
                    end
                end
            end
        end

        function seriesShape(~, el, subs, elPath, typeName, nCells)
            % seriesShape - raise did2:validation:quantityShape when the value
            %   cell EL mixes the two numeric shapes ([one shape for measured
            %   numbers], Jess Haley, 2026-11-17, plan section 8, answer 4):
            %   the old shape is an array of cells of one number each, the new
            %   one is ONE cell whose canonical field (and source_numeric) is
            %   an array (NCELLS is how many cells the value holds); and a cell
            %   states what the source wrote once, as source_value (old) or
            %   source_numeric (new). Which fields are a series is
            %   did2.schema.numericShapeFields' `series` mark.
            if isfield(el, 'source_value') && isfield(el, 'source_numeric')
                error('did2:validation:quantityShape', ...
                    ['"%s" is a %s value cell giving both source_value (old ' ...
                     'shape) and source_numeric (new shape); the source''s ' ...
                     'number has one place.'], elPath, typeName);
            end
            for j = 1:numel(subs)
                d = subs{j};
                if ~isfield(d, 'series') || ~d.series
                    continue;
                end
                name = char(d.name);
                if ~isfield(el, name) || isscalar(el.(name)) || isempty(el.(name))
                    continue;
                end
                if nCells > 1
                    error('did2:validation:quantityShape', ...
                        ['"%s.%s" holds %d numbers in a %s value of %d cells: a ' ...
                         'series is one cell of arrays (new shape) or cells of ' ...
                         'one number each (old shape), not both.'], ...
                        elPath, name, numel(el.(name)), typeName, nCells);
                end
                if isfield(el, 'source_value') && ~isempty(el.source_value)
                    error('did2:validation:quantityShape', ...
                        ['"%s.%s" is a series (new shape), so what the source ' ...
                         'wrote is source_numeric, not source_value (in a %s ' ...
                         'value cell).'], elPath, name, typeName);
                end
            end
        end

        function missingCanonical(~, el, names, elPath, typeName, excused)
            % missingCanonical - raise did2:validation:quantityShape when the
            %   value cell EL (of the class TYPENAME, whose fields are NAMES)
            %   states a source_value but leaves its canonical slot empty (or,
            %   for a class of several canonical slots, every one of them),
            %   and the migration report's gaps (EXCUSED) name neither a field
            %   under the cell nor, for an element of a value array, a field
            %   under the array ([canonical absent only as needs info],
            %   Decided by Jess Haley, 2026-10-30; the scope is in
            %   validateQuantityCells' header).
            if ~any(strcmp(names, 'source_unit'))
                return;
            end
            % `aggregate` and `statistics` say what the value is and what is
            % reported beside it ([a value carries its statistics], Decided
            % by Jess Haley, 2026-12-27; VH-Lab/DID-matlab#745): neither is a
            % canonical, so a cell with a source number and an aggregate but
            % no canonical is still refused
            canon = setdiff(names, {'source_unit', 'source_value', ...
                'source_numeric', 'approximate', 'tolerance', ...
                'aggregate', 'statistics'}, 'stable');
            if isempty(canon)
                return;
            end
            sv = [];
            if isfield(el, 'source_value'); sv = el.source_value; end
            % the new shape's name for it ([one shape for measured numbers])
            if isempty(sv) && isfield(el, 'source_numeric'); sv = el.source_numeric; end
            if ~(isnumeric(sv) && ~isempty(sv))
                return;   % no number stated: not checked here (header)
            end
            for c = 1:numel(canon)
                if isfield(el, canon{c}) && ~isempty(el.(canon{c}))
                    return;   % a canonical is there (NaN included)
                end
            end
            % gap paths write (k) after a struct-array field even for
            % one element; this path does not, so (1) is read as no index
            norm = @(p) regexprep(char(p), '\(1\)', '');
            here = norm(elPath);
            % an element of a value array: one gap for the whole value
            whole = regexprep(char(elPath), '\(\d+\)$', '');
            for k = 1:numel(excused)
                e = norm(excused{k});
                if strcmp(e, here) || startsWith(e, [here '.']) ...
                        || startsWith(char(excused{k}), [whole '.'])
                    return;
                end
            end
            error('did2:validation:quantityShape', ...
                ['"%s" is a %s value cell stating a source_value but no ' ...
                 'canonical "%s". A quantity''s canonical may be absent ' ...
                 'only when the run''s migration report lists it ' ...
                 '([canonical absent only as needs info], Jess Haley, ' ...
                 '2026-10-30).'], elPath, typeName, strjoin(canon, '" or "'));
        end

        function tf = holdsValueCell(obj, defs)
            % holdsValueCell - does any field in DEFS, at any depth, name a
            %   value class? Lets validateQuantityCells skip a structure
            %   (and every element of a long array of them) with no cell in it.
            tf = false;
            for k = 1:numel(defs)
                d = defs{k};
                if ~isstruct(d) || ~isfield(d, 'type')
                    continue;
                end
                if obj.namesValueClass(char(d.type)) ...
                        || (isfield(d, 'leaf_choice') && ~isempty(d.leaf_choice))
                    tf = true;
                    return;
                end
                if isfield(d, 'fields') && ~isempty(d.fields) ...
                        && obj.holdsValueCell(obj.toCellArray(d.fields))
                    tf = true;
                    return;
                end
            end
        end

        function tf = holdsEntryStatistics(obj, defs)
            % holdsEntryStatistics - does DEFS, or any field below it,
            %   declare `statistics` with sub-fields? Lets
            %   validateQuantityCells walk a structure with no value cell in
            %   it (model_fit, polynomial, a named tuning calculator's fit
            %   entry) down to its coefficients, whose `statistics` it
            %   checks ([a value carries its statistics]: "Fit coefficients
            %   take the same `statistics`"; Waltham-Data-Science/did-schema#663).
            tf = false;
            for k = 1:numel(defs)
                d = defs{k};
                if ~isstruct(d) || ~isfield(d, 'fields') || isempty(d.fields)
                    continue;
                end
                if isfield(d, 'name') && strcmp(char(d.name), 'statistics')
                    tf = true;
                    return;
                end
            end
            for k = 1:numel(defs)
                d = defs{k};
                if isstruct(d) && isfield(d, 'fields') && ~isempty(d.fields) ...
                        && obj.holdsEntryStatistics(obj.toCellArray(d.fields))
                    tf = true;
                    return;
                end
            end
        end

        function validateNestedBindings(obj, value, fieldDef, path)
            % validateNestedBindings - apply checkBinding to every sub-field
            %   of FIELDDEF, at any depth, that declares a
            %   `constraints.binding`, for each element of VALUE (a struct,
            %   a struct array, or a cell of structs, as jsondecode gives a
            %   list). PATH is FIELDDEF's path in the document; an element of
            %   a list of several is named PATH(k).
            %
            %   ([binding check reaches nested fields], Decided by Jess
            %   Haley, 2026-12-03, did-schema did_v2_go_forward_class_audit.md,
            %   B2 option A.) One check: the gates (the switch, strength
            %   required, something checkable) and the error ids are
            %   checkBinding's own. A sub-field the element does not carry, or
            %   carries empty ([] / '' / a struct with no fields), is ABSENT
            %   and not judged, as validateField skips an absent field
            %   (whether it may be absent is mustBeNonEmpty's question). Empty
            %   counts as absent here because a list element cannot omit a
            %   key: in a struct array every element has every field, and
            %   coerceStructArray fills a key a ragged JSON list leaves out
            %   with []. An element every field of which is empty or its
            %   blank_value (holdsOnlyBlanks: the placeholder
            %   buildBlankDocument writes for a sub-block or list) is an
            %   absent entry, as validateLeafChoice reads it. Any other
            %   present value, an all-blank {node:'', name:''} in an entry
            %   that says something else included, is passed to checkBinding
            %   as a block's own field is.
            if ~did2.schema.cache.strictMode('BindingConformance')
                return;
            end
            if ~isfield(fieldDef, 'fields') || isempty(fieldDef.fields)
                return;
            end
            subs = obj.toCellArray(fieldDef.fields);
            if ~obj.holdsBinding(subs)
                return;   % nothing below this field is bound
            end
            if isstruct(value)
                elems = num2cell(reshape(value, 1, []));
            elseif iscell(value)
                elems = reshape(value, 1, []);
            else
                return;   % not a shape with sub-fields; validateTypeShape's question
            end
            for e = 1:numel(elems)
                el = elems{e};
                if ~isstruct(el) || ~isscalar(el) || obj.holdsOnlyBlanks(el, subs)
                    continue;   % an element holding only blanks (buildBlankDocument's
                                % placeholder) is an absent entry: not judged
                end
                elPath = path;
                if numel(elems) > 1
                    elPath = sprintf('%s(%d)', path, e);
                end
                for j = 1:numel(subs)
                    subDef = subs{j};
                    if ~isstruct(subDef) || ~isfield(subDef, 'name')
                        continue;
                    end
                    name = char(subDef.name);
                    if ~isfield(el, name) || obj.isEmptyValue(el.(name))
                        continue;   % absent: not judged
                    end
                    v = el.(name);
                    subPath = [elPath '.' name];
                    if isfield(subDef, 'constraints') && isstruct(subDef.constraints) ...
                            && isfield(subDef.constraints, 'binding')
                        did2.schema.cache.checkBinding(v, ...
                            subDef.constraints.binding, subPath, obj.curieRegistry);
                    end
                    obj.validateNestedBindings(v, subDef, subPath);
                end
            end
        end

        function tf = holdsBinding(obj, defs)
            % holdsBinding - does any field in DEFS, at any depth, declare a
            %   `constraints.binding`? Lets validateNestedBindings skip a
            %   structure (and every element of a long list of them) with
            %   no bound field in it.
            tf = false;
            for k = 1:numel(defs)
                d = defs{k};
                if ~isstruct(d)
                    continue;
                end
                if isfield(d, 'constraints') && isstruct(d.constraints) ...
                        && isfield(d.constraints, 'binding')
                    tf = true;
                    return;
                end
                if isfield(d, 'fields') && ~isempty(d.fields) ...
                        && obj.holdsBinding(obj.toCellArray(d.fields))
                    tf = true;
                    return;
                end
            end
        end

        function p = classFile(obj, className)
            % classFile - the schema file of className: the one found under
            %   schemaPath (any depth) when the cache was made, else
            %   <schemaPath>/<className>.json (so a missing class is reported
            %   at the flat path, as before).
            if obj.classFiles.isKey(className)
                p = obj.classFiles(className);
            else
                p = fullfile(obj.schemaPath, [className '.json']);
            end
        end

        function loadRegistry(obj)
            % Each registry is found by its BASENAME under the schema tree
            % (did2.schema.cache.registryFileIn): schemas/registry/ and
            % schemas/generated/ in did-schema's family layout, did_v2/stable/
            % before it, or the flat assembled folder in CI ([schema folders
            % by family], Jess Haley, 2026-10-30). Two files with one
            % basename are an error.
            registryFile = did2.schema.cache.registryFileIn(obj.schemaPath, 'CURIE_lookups_meta.json');
            if isfile(registryFile)
                obj.curieRegistry = jsondecode(fileread(registryFile));
            end
            % the term registry (DID-schema V_eta_term_registry_plan.md,
            % tenet T19); absent before it was built (did-schema main)
            termFile = did2.schema.cache.registryFileIn(obj.schemaPath, 'term_registry_meta.json');
            if isfile(termFile)
                obj.termRegistry = jsondecode(fileread(termFile));
            end
            % the binding registry: a variable's closed value list
            % (`values`, Jess Haley 2026-10-21; did2.schema.valueInSet)
            bindingFile = did2.schema.cache.registryFileIn(obj.schemaPath, 'binding_registry_meta.json');
            if isfile(bindingFile)
                obj.bindingRegistry = jsondecode(fileread(bindingFile));
            end
            % the classes the schema retires (Jess Haley, 2026-10-24,
            % V_eta_go_forward_class_audit.md [V2 builder refuses retired]);
            % absent before did-schema ships it, and then nothing is refused
            dispositionFile = did2.schema.cache.registryFileIn(obj.schemaPath, 'class_disposition_meta.json');
            if isfile(dispositionFile)
                obj.classDisposition = jsondecode(fileread(dispositionFile));
            end
        end

        function out = toCellArray(~, raw)
            if iscell(raw)
                out = raw(:)';
            elseif isstruct(raw)
                out = arrayfun(@(i) raw(i), 1:numel(raw), 'UniformOutput', false);
            else
                out = {raw};
            end
        end

        function tf = fieldIsQueryable(~, fieldDef)
            tf = isstruct(fieldDef) && isfield(fieldDef, 'queryable') ...
                && logical(fieldDef.queryable);
        end

        function [sc, ar] = collectFieldPaths(obj, fieldDef, declaringClass, path)
            % collectFieldPaths - the queryable paths contributed by ONE field,
            %   descending through its DECLARED sub_fields.
            %
            %   A field carrying sub_fields is a composite cell: either a literal
            %   `structure`, or one of the named composite types (voltage,
            %   duration, count, score, ontology_term, ...) whose canonical +
            %   source-provenance layout the schema now declares inline. Both are
            %   treated the same -- what decides the shape is whether sub_fields
            %   exist, NOT the type string.
            %
            %   This is the fix for a real gap: the previous version descended only
            %   into literal `structure` ARRAY fields, so every named value cell
            %   produced no usable path. A dimensioned `value` is mustBeScalar:false
            %   with type 'voltage', which matched neither branch -- 26 of 35 V_eta
            %   data_type composites emitted nothing at all, i.e. no measured value
            %   was indexable.
            %
            %     scalar cell -> dotted scalar paths (an assertion's value.volts)
            %     array cell  -> '[*]' sidecar paths (voltage.value[*].volts)
            %     leaf        -> itself, as before.
            sc = struct('path', {}, 'declaringClass', {}, 'fieldName', {}, ...
                'type', {}, 'column', {}, 'affinity', {});
            ar = struct('path', {}, 'declaringClass', {}, 'parentField', {}, ...
                'parentPath', {}, 'subField', {}, 'type', {}, 'affinity', {});
            if ~obj.fieldIsQueryable(fieldDef)
                return;
            end
            fieldName = char(fieldDef.name);
            fieldType = char(fieldDef.type);
            subs = {};
            if isfield(fieldDef, 'fields') && ~isempty(fieldDef.fields)
                subs = obj.toCellArray(fieldDef.fields);
            end
            if obj.fieldIsScalar(fieldDef)
                if isempty(subs)
                    sc(end+1) = struct( ...
                        'path', path, ...
                        'declaringClass', declaringClass, ...
                        'fieldName', fieldName, ...
                        'type', fieldType, ...
                        'column', did2.schema.cache.columnNameFor(path), ...
                        'affinity', did2.schema.cache.affinityFor(fieldType));
                    return;
                end
                for s = 1:numel(subs)
                    subDef = subs{s};
                    subPath = sprintf('%s.%s', path, char(subDef.name));
                    [s2, a2] = obj.collectFieldPaths(subDef, declaringClass, subPath);
                    sc = [sc, s2]; %#ok<AGROW>
                    ar = [ar, a2]; %#ok<AGROW>
                end
                return;
            end
            % Array-valued cell: one sidecar entry per queryable scalar LEAF
            % sub-field. A sub-field that is itself a composite is skipped -- a
            % sidecar column holds one value per element, not a nested object.
            for s = 1:numel(subs)
                subDef = subs{s};
                if ~obj.fieldIsQueryable(subDef) || ~obj.fieldIsScalar(subDef)
                    continue;
                end
                if isfield(subDef, 'fields') && ~isempty(subDef.fields)
                    continue;
                end
                subName = char(subDef.name);
                subType = char(subDef.type);
                ar(end+1) = struct( ...
                    'path', sprintf('%s[*].%s', path, subName), ...
                    'declaringClass', declaringClass, ...
                    'parentField', fieldName, ...
                    'parentPath', path, ...
                    'subField', subName, ...
                    'type', subType, ...
                    'affinity', did2.schema.cache.affinityFor(subType)); %#ok<AGROW>
            end
        end

        function tf = fieldIsScalar(~, fieldDef)
            % Treat queryable mustBeScalar fields as scalar paths. Fields
            % without an explicit mustBeScalar default to scalar; only
            % mustBeScalar==false marks a field as an array.
            tf = true;
            if isstruct(fieldDef) && isfield(fieldDef, 'mustBeScalar')
                tf = logical(fieldDef.mustBeScalar);
            end
        end

        function elem = elementAt(obj, raw, idx)
            cells = obj.toCellArray(raw);
            elem = cells{idx};
        end

        function names = superclassClassNames(obj, raw)
            % Extract the class_name from each entry of a
            % document_class.superclasses array. Accepts the empty
            % array `[]` (jsondecode of `[]`), an empty struct array,
            % a single struct, or an N-element struct array. Raises
            % did2:validation:badSuperclassEntry on malformed entries.
            if isempty(raw)
                names = {};
                return;
            end
            cells = obj.toCellArray(raw);
            names = cell(1, numel(cells));
            for k = 1:numel(cells)
                entry = cells{k};
                if ~isstruct(entry) || ~isfield(entry, 'class_name') ...
                        || isempty(entry.class_name)
                    error('did2:validation:badSuperclassEntry', ...
                        ['document_class.superclasses(%d) is missing ' ...
                         'class_name; every snapshot entry must carry ' ...
                         'at least class_name.'], k);
                end
                names{k} = char(entry.class_name);
            end
        end

        function block = buildBlockFromEntries(obj, blockClass, fieldsByBlock)
            % buildBlockFromEntries - populate one property block from
            %   the placement-resolved field entries for `blockClass`
            %   (from resolvePlacement(.).fieldsByBlock). Honors
            %   `blank_value` per field. Base block also receives a
            %   fresh did_uid for `id` and a UTC timestamp for
            %   `datestamp`.
            block = struct();
            if isKey(fieldsByBlock, blockClass)
                entries = fieldsByBlock(blockClass);
                for f = 1:numel(entries)
                    fieldDef = entries(f).fieldDef;
                    fieldName = char(fieldDef.name);
                    blank = fieldDef.blank_value;
                    fieldType = char(fieldDef.type);
                    if strcmp(fieldType, 'structure') ...
                            && (isempty(blank) || (isstruct(blank) && isempty(fieldnames(blank))))
                        block.(fieldName) = obj.buildBlankStructure(fieldDef);
                    else
                        block.(fieldName) = blank;
                    end
                end
            end
            if any(strcmp(blockClass, {'base', 'document'}))   % the root (rootClassName)
                if isfield(block, 'id')
                    block.id = did.ido.unique_id();
                end
                % the creation time, under the name the root declares
                for stamp = {'datestamp', 'creation_timestamp', 'document_creation_timestamp'}
                    if isfield(block, stamp{1})
                        block.(stamp{1}) = did2.schema.cache.currentUTCTimestamp();
                    end
                end
            end
        end

        function s = buildBlankStructure(obj, fieldDef)
            s = struct();
            if ~isfield(fieldDef, 'fields') || isempty(fieldDef.fields)
                return;
            end
            entries = obj.toCellArray(fieldDef.fields);
            for k = 1:numel(entries)
                subDef = entries{k};
                subName = char(subDef.name);
                subBlank = subDef.blank_value;
                subType = char(subDef.type);
                if strcmp(subType, 'structure') ...
                        && (isempty(subBlank) || (isstruct(subBlank) && isempty(fieldnames(subBlank))))
                    s.(subName) = obj.buildBlankStructure(subDef);
                else
                    s.(subName) = subBlank;
                end
            end
        end

        function validateField(obj, block, fieldDef, blockClass, fieldName, excused)
            % validateField - apply type, mustBe* flags, and
            %   constraints for one field against the property block.
            %   Skips absent fields unless the schema marks them
            %   mustBeNonEmpty. EXCUSED (default {}) lists the
            %   '<block>.<field>' paths the migration report lists as gaps
            %   of the document: such a field may be absent or empty
            %   ([gap accepted when the report lists it]).
            if nargin < 6
                excused = {};
            end
            mustBeNonEmpty = logical(fieldDef.mustBeNonEmpty);
            % the field's path in the document: '<block>.<field>', or on a
            % flat document (BLOCKCLASS '', validateFlatFields) '<field>'
            if isempty(blockClass)
                qualifiedName = fieldName;
            else
                qualifiedName = sprintf('%s.%s', blockClass, fieldName);
            end
            if mustBeNonEmpty && any(strcmp(qualifiedName, excused))
                mustBeNonEmpty = false;
            end
            if ~isfield(block, fieldName)
                if mustBeNonEmpty
                    error('did2:validation:missingField', ...
                        'Required field "%s" is missing.', qualifiedName);
                end
                return;
            end
            value = block.(fieldName);
            fieldType = char(fieldDef.type);
            % logical's value cell: `value` today, or the field named for the
            % kind on a schema that names the cell so ([a quantity cell is
            % named for its kind], Jess Haley, 2026-12-02; did-schema #414),
            % so a flat document's cell is refused exactly as a nested one's
            isLogicalCell = any(strcmp(fieldName, {'value', 'logical'}));
            logicalBlock = isLogicalCell ...
                && did2.schema.cache.declaresLogicalBlock(fieldDef);
            if isLogicalCell && isstruct(value) ...
                    && (strcmp(fieldType, 'boolean') || logicalBlock)
                % logical's `value`: the block {logical: true/false} ([one
                % shape for measured numbers], Jess Haley, 2026-11-17, plan
                % section 3), whose one field is checked as the bare value
                % was. Where the schema declares `value` a bare `boolean`
                % (did-schema before #346's value-cell step) the old bare
                % true/false is read too; where it declares the block, the
                % bare value is not a struct and is refused below as one.
                if ~isscalar(value) || ~isequal(fieldnames(value), {'logical'})
                    error('did2:validation:typeMismatch', ...
                        'Field "%s" must be the block {logical: boolean}.', ...
                        qualifiedName);
                end
                value = value.logical;
                qualifiedName = [qualifiedName '.logical'];
                fieldType = 'boolean';
            end
            isList = isfield(fieldDef, 'mustBeScalar') && ~logical(fieldDef.mustBeScalar);
            obj.validateTypeShape(value, fieldType, qualifiedName, isList);

            mustBeScalar   = logical(fieldDef.mustBeScalar);
            mustNotHaveNaN = logical(fieldDef.mustNotHaveNaN);
            if mustBeNonEmpty && obj.isEmptyValue(value)
                error('did2:validation:emptyField', ...
                    'Field "%s" is required to be non-empty.', qualifiedName);
            end
            % ---- #38: present, but saying nothing ------------------------
            % A SEPARATE predicate and a SEPARATE error id rather than a
            % wider isEmptyValue. Two reasons. (1) isEmptyValue answers a
            % general question -- "is there a value here" -- and an
            % all-blank ontology_term genuinely IS a value, structurally;
            % what it is not is INFORMATIVE. (2) A distinct id keeps the
            % corpus quarantine histogram legible: turning this switch on
            % must be readable as its own row, not as a jump in the
            % pre-existing emptyField count.
            %
            % ARMED BY DEFAULT since 2026-08-10 (team's call; evidence and
            % caveat are in strictMode). This comment read "OFF BY DEFAULT:
            % see the class header" while pointing at a class header that
            % also said off -- two stale statements agreeing with each other
            % is not corroboration, it is one error copied.
            if mustBeNonEmpty ...
                    && did2.schema.cache.strictMode('NonVacuousFields') ...
                    && obj.isVacuousValue(value)
                error('did2:validation:vacuousField', ...
                    ['Field "%s" is required to be non-empty and is ' ...
                     'present, but every leaf of it is blank. A ' ...
                     'composite whose every cell is its blank_value ' ...
                     'satisfies the letter of mustBeNonEmpty while ' ...
                     'recording nothing.'], qualifiedName);
            end
            if mustBeScalar && ~obj.isScalarValue(value, fieldType)
                error('did2:validation:notScalar', ...
                    'Field "%s" is required to be scalar.', qualifiedName);
            end
            if mustNotHaveNaN && isnumeric(value) && any(isnan(value(:)))
                error('did2:validation:nanValue', ...
                    'Field "%s" contains NaN.', qualifiedName);
            end
            constraints = fieldDef.constraints;
            if isstruct(constraints) && ~isempty(fieldnames(constraints))
                obj.validateConstraints(value, constraints, fieldType, qualifiedName);
            end
            % ---- [binding check reaches nested fields] -------------------
            % (Decided by Jess Haley, 2026-12-03, did-schema
            % did_v2_go_forward_class_audit.md, B2 option A.) A bound field
            % inside this field's value, at any depth (method.parameters(k)
            % .variable, statement.conditions(k).variable, data.dimensions(k)
            % .term, relative_time_reference.value.clock, ...), is checked by
            % the same checkBinding as a block's own field. Before this, only
            % the block's own fields reached it.
            obj.validateNestedBindings(value, fieldDef, qualifiedName);
            % ---- [quantity reference type]: a wrongly shaped quantity ------
            % Jess Haley, 2026-10-27 (did-schema V_eta_go_forward_class_audit.md;
            % #66 "is done when ... a wrongly shaped quantity fails
            % validation"). Every value cell this field holds, at any depth
            % (chemical.value.concentration, formulation.value.ingredients(k).mass,
            % a voltage's own value), must carry only the fields its value
            % class declares, each of its declared type. Before this, nothing
            % below a block field's own type was read.
            if did2.schema.cache.strictMode('QuantityShape')
                obj.validateQuantityCells(value, fieldDef, qualifiedName, false, excused);
            end
        end

        function entries = flatEntries(obj, info)
            % flatEntries - every field entry of INFO (resolvePlacementFor),
            %   in chain order, as one list: the fields of a FLAT document
            %   (every v2 document), where no class has a block of its own. Struct array
            %   with fieldDef, declaringClass and placement, as fieldsByBlock
            %   holds them. A name two classes of one document declare is
            %   listed once per declaration, so validateFlatFields checks the
            %   value against each (the strictest constraint holds; types
            %   that differ cannot both pass).
            entries = struct('fieldDef', {}, 'declaringClass', {}, 'placement', {});
            for k = 1:numel(info.blocksContributed)
                b = info.blocksContributed{k};
                if ~isKey(info.fieldsByBlock, b)
                    continue;
                end
                e = info.fieldsByBlock(b);
                for j = 1:numel(e)
                    entries(end+1) = struct('fieldDef', e(j).fieldDef, ...
                        'declaringClass', e(j).declaringClass, ...
                        'placement', e(j).placement); %#ok<AGROW>
                end
            end
        end

        function validateFlatFields(obj, s, info, excused)
            % validateFlatFields - validateDocument's field checks for a FLAT
            %   document (every v2 document): each declared field is read at the top
            %   level of S and checked as validateField checks a block's;
            %   then every top-level key must be a declared field or an
            %   envelope key (document_class, depends_on, file, files). A
            %   nested v2 document fails here on its first block name
            %   ([no nested v2; layout switch is temporary], Jess Haley,
            %   2026-12-01: a v2 document on a flat schema is flat).
            entries = obj.flatEntries(info);
            declared = cell(1, numel(entries));
            for f = 1:numel(entries)
                declared{f} = char(entries(f).fieldDef.name);
            end
            % the keys first, so a nested document is refused for what it is
            % (a block where a field belongs), not for the field it lacks
            allowed = [declared, {'document_class', 'depends_on', 'file', 'files'}];
            topFns = fieldnames(s);
            for k = 1:numel(topFns)
                fn = topFns{k};
                if ~any(strcmp(fn, allowed))
                    error('did2:validation:undeclaredField', ...
                        ['Flat document carries undeclared field "%s". On a ' ...
                         'flat schema every top-level key is a field the ' ...
                         'class chain declares or an envelope key ' ...
                         '(document_class, depends_on, file, files).'], fn);
                end
            end
            for f = 1:numel(entries)
                obj.validateField(s, entries(f).fieldDef, '', declared{f}, excused);
            end
        end

        function tf = isEmptyValue(~, value)
            % NOTE (#38): a struct is "empty" here only when it has NO
            % FIELDNAMES. That is the hole -- {node:'', name:''} has two
            % fieldnames and so passes. isVacuousValue below is the
            % companion test; this one is deliberately left as it was, so
            % that a genuinely empty value keeps raising emptyField and an
            % all-blank one raises vacuousField.
            if isstring(value)
                tf = all(strlength(value) == 0);
            elseif ischar(value)
                tf = isempty(value);
            elseif isstruct(value)
                tf = isempty(value) || isempty(fieldnames(value));
            else
                tf = isempty(value);
            end
        end

        function tf = valueIsNowhere(obj, s, info, ancestors)
            % valueIsNowhere - true when a document of a class declaring
            %   rule `value_inline_or_body` (on `value`) has a blank inline
            %   value, `external` (or the old `data_body`) not true, and no
            %   non-empty `value_id` edge.
            tf = false;
            if ~any(strcmp(ancestors, 'value')) || ~obj.hasClass('value')
                return;
            end
            vs = obj.getClass('value');
            if ~isfield(vs, 'rules') || isempty(vs.rules)
                return;
            end
            r = vs.rules;
            if iscell(r)
                names = cellfun(@(x) char(x.name), r, 'UniformOutput', false);
            else
                names = arrayfun(@(x) char(x.name), r, 'UniformOutput', false);
            end
            if ~any(strcmp(names, 'value_inline_or_body'))
                return;
            end
            % the value cell and its data-body flag (valueCellIn: the cell
            % under the name the schema gives it, and the flag `external`,
            % or `data_body`, its name before [data_body flag is external])
            [value, external] = obj.valueCellIn(s);
            if external
                return;
            end
            if isfield(s, 'depends_on') && ~isempty(s.depends_on)
                d = s.depends_on;
                for k = 1:numel(d)
                    if iscell(d); e = d{k}; else; e = d(k); end
                    if ~strcmp(char(e.name), 'value_id'); continue; end
                    id = '';
                    if isfield(e, 'document_id') && ~isempty(e.document_id)
                        id = e.document_id;
                    elseif isfield(e, 'value') && ~isempty(e.value)
                        id = e.value;
                    end
                    if ~isempty(id)
                        return;
                    end
                end
            end
            if isempty(value) || (isstruct(value) && isempty(fieldnames(value))) ...
                    || (ischar(value) && isempty(strtrim(value))) ...
                    || obj.isVacuousValue(value)
                % [formulation amount needs info] (Jess Haley, 2026-10-31,
                % did-schema did_v2_go_forward_class_audit.md; docs/V2_PLAN.md
                % G67 (a)): a blank value the migration report lists as a gap -- the value
                % or a field within it, <block>.value... -- is not nowhere:
                % the source never stated it.
                tf = ~did2.schema.reportedGapNamesValue(s);
            end
        end

        function tf = isVacuousValue(obj, value)
            % isVacuousValue - PRESENT, but carrying nothing: a struct
            %   every leaf of which is blank, recursively (#38).
            %
            %   Deliberately mirrors did2.validate.silentLoss/isVacuous, so
            %   that the count the census reports is the count enforcement
            %   would quarantine. If these two ever disagree, the census
            %   stops predicting the gate -- which is the failure mode this
            %   whole repair track exists to close.
            %
            %   The rules, and why each is that way:
            %     - a non-struct is NEVER vacuous. '' and [] are plain
            %       empties; isEmptyValue already catches those, and
            %       double-reporting them would drown the new signal.
            %     - a struct with NO FIELDNAMES is NOT vacuous, same
            %       reason: isEmptyValue already calls it empty.
            %     - a real numeric 0 or a logical false IS a value. A
            %       recorded zero is a measurement, not a blank.
            %     - whitespace-only char counts as blank.
            %     - a struct ARRAY is vacuous only if EVERY element is.
            tf = false;
            if ~isstruct(value) || isempty(value); return; end
            fn = fieldnames(value);
            if isempty(fn); return; end
            for k = 1:numel(value)
                for f = 1:numel(fn)
                    v = value(k).(fn{f});
                    if isstruct(v)
                        if ~obj.isVacuousValue(v) ...
                                && ~(isempty(v) || isempty(fieldnames(v)))
                            return;
                        end
                    elseif ~isempty(v)
                        if islogical(v) || isnumeric(v)
                            return;
                        end
                        if ischar(v) && ~isempty(strtrim(v)); return; end
                        if isstring(v) && any(strlength(strtrim(v)) > 0); return; end
                    end
                end
            end
            tf = true;
        end

        function tf = isScalarValue(~, value, fieldType)
            switch fieldType
                case {'char', 'string', 'did_uid', 'timestamp', 'date'}
                    tf = (ischar(value) && (isempty(value) || size(value,1) <= 1)) ...
                        || (isstring(value) && isscalar(value));
                case 'number_or_text'
                    % one row of text is one value, as for char; a number is one number
                    tf = (ischar(value) && (isempty(value) || size(value,1) <= 1)) ...
                        || (isstring(value) && isscalar(value)) ...
                        || (isnumeric(value) && isscalar(value));
                otherwise
                    tf = isscalar(value);
            end
        end

        function validateTypeShape(~, value, fieldType, qualifiedName, isList)
            % ISLIST (default false): the field is mustBeScalar false. A
            % `char` list is a list of text, checked as `string` is: did-schema
            % types its lists of text `char` with mustBeScalar false, as every
            % other list is its primitive (Decided by Jess Haley, 2026-12-27
            % [one consistency batch], did_v2_go_forward_class_audit.md; the
            % 2026-12-27 v2 schema review's D7; VH-Lab/DID-matlab#750), and
            % `string` until then. Both spellings accept the same values.
            if nargin >= 5 && isList && strcmp(fieldType, 'char')
                fieldType = 'string';
            end
            switch fieldType
                case {'char', 'did_uid', 'timestamp', 'date'}
                    if ~(ischar(value) || (isstring(value) && isscalar(value)))
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be char/string (type %s).', qualifiedName, fieldType);
                    end
                case 'string'
                    % Accept char, string array, or cell-of-chars.
                    % MATLAB's jsondecode produces a cell-of-chars for
                    % JSON arrays of strings (e.g., `["a", "b"]`); the
                    % string-type field is intended to hold either a
                    % single string or an array, so all three forms
                    % are equivalent for the type-shape check. Also
                    % accept an empty numeric array as a degenerate
                    % "no value set" sentinel (matches what jsondecode
                    % returns for JSON `[]`, and what schemas declare
                    % as the default `blank_value`).
                    ok = ischar(value) || isstring(value);
                    if ~ok && iscell(value)
                        ok = all(cellfun(@(c) ischar(c) || (isstring(c) && isscalar(c)), value(:)));
                    end
                    if ~ok && isnumeric(value) && isempty(value)
                        ok = true;
                    end
                    if ~ok
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be string.', qualifiedName);
                    end
                case 'boolean'
                    if ~(islogical(value) || (isnumeric(value) && all(value(:) == 0 | value(:) == 1)))
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be boolean.', qualifiedName);
                    end
                case 'integer'
                    % a whole number or NaN, a missing position stored as a
                    % literal NaN (Jess Haley 2026-10-22 [missing integers],
                    % O4a); a field's mustNotHaveNaN still refuses NaN
                    if ~isnumeric(value) || any(mod(value(~isnan(value)), 1) ~= 0)
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be integer.', qualifiedName);
                    end
                case {'double', 'matrix'}
                    if ~isnumeric(value)
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be numeric.', qualifiedName);
                    end
                case 'number_or_text'
                    % [source numeric is number or text] (Jess Haley,
                    % 2026-11-19, did-schema did_v2_numeric_shape_plan.md
                    % [numeric step 3 leftovers] (1)): what the source wrote,
                    % in its own type -- a real number, or one row of text.
                    % Not true/false, a struct or a cell.
                    isText = (ischar(value) && (isempty(value) || isrow(value))) ...
                        || (isstring(value) && isscalar(value));
                    if ~(isText || (isnumeric(value) && isreal(value)))
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be a number or text (type number_or_text).', ...
                            qualifiedName);
                    end
                case 'structure'
                    if ~isstruct(value)
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be a struct.', qualifiedName);
                    end
                % `time` JOINS `duration`, it does not replace it. V_eta renamed
                % the composite (DID-schema TEAM-SIGN-OFF [time dtype],
                % V_eta_tenet_audit.md, 2026-08-17) and this cache validates
                % V_zeta and V_eta schemas alike, so dropping `duration` would
                % stop struct-checking every V_zeta `scalar_duration`. And note
                % what the `otherwise` arm below does with a type it has never
                % heard of: it TOLERATES it. A renamed composite missing from
                % this list is not a loud failure -- it is a field that silently
                % stops being checked, which is the shape of defect this
                % repository keeps paying for.
                case {'duration','time','volume','mass','length','voltage','current','frequency','concentration','ontology_term'}
                    if ~isstruct(value)
                        error('did2:validation:typeMismatch', ...
                            'Field "%s" must be a struct (named composite type %s).', ...
                            qualifiedName, fieldType);
                    end
                otherwise
                    % Unknown type - tolerated; the meta-schema's enum gates
                    % new types, so an unknown means tooling drift.
            end
        end

        function validateConstraints(obj, value, constraints, ~, qualifiedName)
            cnames = fieldnames(constraints);
            for k = 1:numel(cnames)
                cname = cnames{k};
                cval = constraints.(cname);
                switch cname
                    case 'maxLength'
                        len = did2.schema.cache.stringLength(value);
                        if len > cval
                            error('did2:validation:maxLength', ...
                                'Field "%s" exceeds maxLength %d (got %d).', qualifiedName, cval, len);
                        end
                    case 'minLength'
                        len = did2.schema.cache.stringLength(value);
                        if len < cval
                            error('did2:validation:minLength', ...
                                'Field "%s" below minLength %d (got %d).', qualifiedName, cval, len);
                        end
                    case 'minimum'
                        if isnumeric(value) && any(value(:) < cval)
                            error('did2:validation:minimum', ...
                                'Field "%s" below minimum %g.', qualifiedName, cval);
                        end
                    case 'maximum'
                        if isnumeric(value) && any(value(:) > cval)
                            error('did2:validation:maximum', ...
                                'Field "%s" above maximum %g.', qualifiedName, cval);
                        end
                    case 'enum'
                        choices = string(cval);
                        v = string(value);
                        if ~any(strcmp(v, choices))
                            error('did2:validation:enum', ...
                                'Field "%s" value "%s" not in enum.', qualifiedName, v);
                        end
                    case 'binding'
                        % #32 (T8). The SIXTH constraint keyword, and the
                        % first one that is gated: see checkBinding, and
                        % strictMode('BindingConformance') (armed by
                        % default). With the switch off this call returns
                        % before it looks at the value.
                        % Bound fields nested inside this one are checked
                        % by validateNestedBindings, through the same
                        % checkBinding.
                        did2.schema.cache.checkBinding(value, cval, qualifiedName, ...
                            obj.curieRegistry);
                    otherwise
                        % Unrecognised constraint keys are tolerated;
                        % `pattern` and similar can be added later.
                end
            end
        end

        function tf = classIsAbstract(~, classSchema)
            % classIsAbstract - true if the document_class header carries
            %   `abstract: true`.
            tf = false;
            if ~isstruct(classSchema) || ~isfield(classSchema, 'document_class')
                return;
            end
            dc = classSchema.document_class;
            if ~isstruct(dc) || ~isfield(dc, 'abstract')
                return;
            end
            abstractVal = dc.abstract;
            tf = (islogical(abstractVal) && abstractVal) ...
                || (isnumeric(abstractVal) && abstractVal == 1);
        end

        function placement = fieldPlacement(~, fieldDef)
            % fieldPlacement - return the field's `placement` value,
            %   defaulting to 'declaring_class' when the key is absent
            %   or empty.
            placement = 'declaring_class';
            if ~isstruct(fieldDef) || ~isfield(fieldDef, 'placement')
                return;
            end
            raw = fieldDef.placement;
            if isempty(raw)
                return;
            end
            placement = char(raw);
        end
    end
end
