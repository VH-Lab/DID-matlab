classdef document < handle
    % did2.document  v2 document object.
    %
    %   Holds a single v2 document in the class-scoped wire shape
    %   (see the v2 SPEC's "JSON Format: Document Instances"), validates
    %   it against the v2 schema set, and serialises it back to JSON.
    %
    %   In-memory representation. The v2 document shape carries a
    %   top-level `document_class` header (with sub-keys `class_name`,
    %   `class_version`, `superclasses`), plus a top-level `depends_on`
    %   array, plus one property block per class in the chain keyed by
    %   class name. After v2's "drop underscore prefixes" pass,
    %   every key in the wire shape is a valid MATLAB struct field name,
    %   so the in-memory representation is the JSON shape verbatim.
    %   `jsonencode`/`jsondecode` round-trip without any name-rewrite
    %   pass.
    %
    %   did2.document Properties:
    %       documentProperties - struct mirroring the v2 JSON shape.
    %
    %   did2.document Methods:
    %       document     - construct from JSON text, a struct, or
    %                      (className, valueStruct).
    %       get          - dot-path getter into documentProperties.
    %       set          - dot-path setter into documentProperties.
    %       iterate      - element iterator over an array-of-structure path.
    %       toJSON       - serialise to v2 JSON text.
    %       toStruct     - return the underlying struct.
    %       className    - shorthand for document_class.class_name.
    %       classVersion - shorthand for document_class.class_version.
    %       validate     - validate this document against its schema.
    %
    %   did2.document Static Methods:
    %       idOf         - a document's id in either layout: `id` (flat v2),
    %                      else `base.id` (nested: did_v1, and v2 until
    %                      did-schema switches to the flat layout).
    %       setIdOf      - a document struct with its id replaced, where
    %                      its layout keeps it (`id` or `base.id`).
    %       blockOf      - the fields of one class of a document in either
    %                      layout: its block (nested), or the document
    %                      itself when flat and the class is in its chain.
    %       fromJSON     - construct from a JSON string.
    %       fromStruct   - construct from a struct.
    %       blank        - construct a blank instance of the named class.
    %
    %   See also: did2.schema.cache.

    properties
        documentProperties (1,1) struct = struct()
    end

    properties (Access = private)
        schemaCacheHandle = []
        % the cache this document was last validated with; toJSON asks it
        % which fields are `matrix` (see toJSON)
        validatedCacheHandle = []
    end

    methods
        function obj = document(varargin)
            % document - construct a did2.document.
            %
            %   D = did2.document() creates an empty document.
            %   D = did2.document(jsonText) parses a JSON string.
            %   D = did2.document(s) wraps an existing struct.
            %   D = did2.document(className, valueStruct) builds a blank
            %       instance of className and overlays valueStruct.

            if nargin == 0
                return;
            end

            firstArg = varargin{1};
            if nargin == 1 && (ischar(firstArg) || (isstring(firstArg) && isscalar(firstArg)))
                obj.documentProperties = did2.document.parseJSONText(firstArg);
            elseif nargin == 1 && isstruct(firstArg)
                obj.documentProperties = firstArg;
            elseif nargin >= 1 && (ischar(firstArg) || (isstring(firstArg) && isscalar(firstArg))) ...
                    && nargin == 2 && isstruct(varargin{2})
                obj.documentProperties = did2.document.buildBlank(char(firstArg));
                obj.documentProperties = did2.document.mergeStruct( ...
                    obj.documentProperties, varargin{2});
            else
                error('did2:document:badInput', ...
                    'did2.document accepts (), (jsonText), (struct), or (className, valueStruct).');
            end
        end

        function value = get(obj, fieldPath)
            % get - read documentProperties at a dot-path.
            %
            %   v = doc.get('base.id') returns the id from the base
            %   property block. `[*]` array iteration is handled by
            %   `iterate(arrayPath)`, not by this method.
            %   'base.session_id' is read from the `session_id` edge when
            %   the document has no such field (see did2.schema.cache.sessionIdOf).
            %   'base.id' is read from the top-level `id` of a FLAT document
            %   (one with `id` and no `base` block; see idOf).
            %   '<class>.<field>' is read from the top-level `<field>` of a
            %   FLAT document whose class chain holds <class>, when the
            %   document has no top-level field named <class> (see
            %   classPrefixedRest; removed with the switch, step 10).
            arguments
                obj
                fieldPath (1,:) char
            end
            if strcmp(fieldPath, 'base.id')
                % THE SECOND ALIAS, which did2.query answers too: a flat
                % document (did-schema [flat document layout is the target],
                % Jess Haley, 2026-11-30) keeps its id at `id`, and the many
                % callers that read 'base.id' read it there. Only READ, and
                % only for a document with no `base` block, so a nested
                % document reads exactly as before.
                p = obj.documentProperties;
                if ~isfield(p, 'base') && isfield(p, 'id')
                    value = p.id;
                    return;
                end
            end
            if strcmp(fieldPath, 'base.session_id')
                % THE ONE ALIAS, the same one did2.query answers: on a V_eta
                % schema where `base.session_id` became the required
                % `session_id` edge (did-schema
                % V_eta_relation_inheritance_plan.md, 2026-10-20), a document
                % without the field reads its session id from the edge. Only
                % READ: set() still writes the literal path.
                p = obj.documentProperties;
                if ~(isfield(p, 'base') && isstruct(p.base) && isfield(p.base, 'session_id'))
                    value = did2.schema.cache.sessionIdOf(p);
                    if ~isempty(value)
                        return;
                    end
                end
            end
            % [class-prefixed reads through the switch window] (did-schema
            % docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
            % 2026-12-03; did-schema#414). REMOVED WITH THE SWITCH (step
            % 10), with the base.id alias above. Only READ: set() still
            % writes the literal path. A nested document reads as before.
            rest = did2.document.classPrefixedRest(obj.documentProperties, fieldPath);
            if ~isempty(rest)
                fieldPath = rest;
            end
            value = did2.document.dotPathGet(obj.documentProperties, fieldPath);
        end

        function obj = set(obj, fieldPath, value)
            % set - write a value at a dot-path inside documentProperties.
            arguments
                obj
                fieldPath (1,:) char
                value
            end
            obj.documentProperties = did2.document.dotPathSet( ...
                obj.documentProperties, fieldPath, value);
        end

        function elements = iterate(obj, arrayPath)
            % iterate - return the element list at an array-of-structure path.
            arguments
                obj
                arrayPath (1,:) char
            end
            elements = did2.document.dotPathGet(obj.documentProperties, arrayPath);
            if isempty(elements)
                elements = struct([]);
            elseif ~isstruct(elements)
                error('did2:document:notArrayOfStructure', ...
                    'Path "%s" is not an array-of-structure field.', arrayPath);
            end
        end

        function jsonText = toJSON(obj, opts)
            % toJSON - serialise documentProperties to v2 JSON text.
            %
            %   TXT = D.toJSON() / D.toJSON('PrettyPrint', true,
            %   'SchemaCache', C)
            %
            %   `jsonencode`, except for a field the schema types `matrix`
            %   (data_body AMENDMENT 4, did-schema #88: a numeric N-D array,
            %   "row-major as JSON nested arrays"). `jsonencode` writes a 1xN
            %   row and an Nx1 column alike as a flat [a,b,c], and `jsondecode`
            %   reads every flat array back as a COLUMN, so a row vector would
            %   come back transposed. A non-empty `matrix` value is therefore
            %   written with EVERY dimension present: a 1xN row is [[a,b,c]],
            %   an Nx1 column [[a],[b],[c]], an n x 3 palette [[r,g,b],...], a
            %   scalar [[x]] -- and plain `jsondecode` reads each back at the
            %   shape it was written. The exception is a single number in a
            %   list item's `numeric` or `source_numeric`, which is written
            %   plain ([numeric shape details] (3), Jess Haley, 2026-11-17). Numbers are written in the shortest
            %   decimal (15 to 17 significant digits) that reads back to the
            %   same double; a non-finite one is NaN, Infinity or -Infinity, as
            %   the rest of the text writes it (below).
            %
            %   NON-FINITE NUMBERS ARE WRITTEN AS V1 WRITES THEM (Jess Haley,
            %   2026-10-21, did-schema V_eta_go_forward_class_audit.md: "An
            %   unrecorded amount is written as NaN in its quantity [...], and
            %   V2 stores NaN the way V1 does"). v1 encodes with
            %   did.datastructures.jsonencodenan, i.e. jsonencode(...,
            %   'ConvertInfAndNaN', false): the literals NaN, Infinity and
            %   -Infinity, which jsondecode reads back. Plain jsonencode writes
            %   null, and jsondecode reads a scalar null back as [] -- a NaN
            %   amount would come out of the database ABSENT. SQLite's JSON
            %   functions read the literals as JSON5 (NaN as null, Infinity as
            %   a real); testSqliteDbNonFinite pins all of it.
            %
            %   Which fields are matrices is asked of the schema
            %   (did2.schema.cache/matrixFieldPaths): the cache given here,
            %   else the one this document was last validated with (so a
            %   did2.database.sqlitedb write, which validates and then calls
            %   toJSON, uses the database's own), else the shared one. When no
            %   schema can say -- an unknown class, no schema path -- the text
            %   is plain `jsonencode`, as it always was; so is every document
            %   whose class declares no `matrix` field.
            arguments
                obj
                opts.PrettyPrint (1,1) logical = false
                opts.SchemaCache = []
            end
            paths = obj.matrixPaths(opts.SchemaCache);
            if isempty(paths)
                jsonText = jsonencode(obj.documentProperties, ...
                    'ConvertInfAndNaN', false, 'PrettyPrint', opts.PrettyPrint);
                return;
            end
            jsonText = did2.document.encodeWithMatrices( ...
                obj.documentProperties, paths, opts.PrettyPrint);
        end

        function s = toStruct(obj)
            s = obj.documentProperties;
        end

        function name = className(obj)
            % className - the document's `document_class.class_name`.
            if isfield(obj.documentProperties, 'document_class') ...
                    && isstruct(obj.documentProperties.document_class) ...
                    && isfield(obj.documentProperties.document_class, 'class_name')
                name = char(obj.documentProperties.document_class.class_name);
            else
                error('did2:document:missingField', ...
                    'Document has no document_class.class_name.');
            end
        end

        function v = classVersion(obj)
            % classVersion - the document's `document_class.class_version`.
            if isfield(obj.documentProperties, 'document_class') ...
                    && isstruct(obj.documentProperties.document_class) ...
                    && isfield(obj.documentProperties.document_class, 'class_version')
                v = char(obj.documentProperties.document_class.class_version);
            else
                error('did2:document:missingField', ...
                    'Document has no document_class.class_version.');
            end
        end

        function validate(obj, opts)
            % validate - check this document against its v2 schema.
            arguments
                obj
                opts.SchemaCache = []
            end
            cache = obj.resolveSchemaCache(opts.SchemaCache);
            cache.validateDocument(obj);
            % remembered for toJSON only (which fields are matrices): a
            % database validates with its own cache and then serialises
            obj.validatedCacheHandle = cache;
        end
    end

    methods (Static)
        function obj = fromJSON(jsonText, opts)
            % fromJSON - parse JSON document text.
            %
            %   D = did2.document.fromJSON(TXT)
            %   D = did2.document.fromJSON(TXT, 'SchemaCache', C)
            %
            %   PASS THE CACHE WHEN THE TEXT CAME OUT OF A DATABASE. JSON
            %   cannot carry every MATLAB shape -- an empty array of
            %   structs decodes as a 0x0 double, and a ragged array of
            %   objects decodes as a cell -- so a document that validated
            %   on the way in can fail on the way out. `rehydrate` restores
            %   the declared shapes, and it needs a schema to do it.
            %
            %   WITHOUT a cache this is raw `jsondecode` shapes, on
            %   purpose: this is the low-level parser, the scaffold tests
            %   use it with no schema path set, and silently reaching for
            %   the singleton would make those depend on global state.
            %   `did2.database.sqlitedb` -- which is where the round trip
            %   actually happens, and which already resolves a cache for
            %   `add` -- passes one at every read site.
            arguments
                jsonText (1,:) char
                opts.SchemaCache = []
            end
            obj = did2.document(jsonText);
            if ~isempty(opts.SchemaCache)
                obj.documentProperties = ...
                    opts.SchemaCache.rehydrate(obj.documentProperties);
            end
        end

        function obj = fromStruct(s)
            arguments
                s (1,1) struct
            end
            obj = did2.document(s);
        end

        function id = idOf(doc)
            % idOf - the id of a document, in either layout.
            %
            %   ID = did2.document.idOf(DOC) returns, as char, DOC's top-level
            %   `id` when DOC has one and no `base` block (a FLAT v2 document,
            %   did-schema [flat document layout is the target], Jess Haley,
            %   2026-11-30), else DOC's `base.id` (a NESTED document: every
            %   did_v1 document, and every v2 document until did-schema
            %   switches layout), else '' (neither). DOC is a did2.document
            %   or a document struct.
            %
            %   WHY BY THE DOCUMENT'S SHAPE AND NOT THE SCHEMA'S LAYOUT. On a
            %   flat schema both shapes are stored side by side, a carried
            %   did_v1 document keeping `base.id` ([no nested v2; layout
            %   switch is temporary], Jess Haley, 2026-12-01: "documents will
            %   either be v1 nested or v2 flat"), so the id is wherever the
            %   document keeps it, and no schema is needed to read it.
            if isa(doc, 'did2.document')
                doc = doc.documentProperties;
            end
            id = '';
            if ~isstruct(doc) || ~isscalar(doc)
                return;
            end
            if ~isfield(doc, 'base') && isfield(doc, 'id')
                id = char(doc.id);
            elseif isfield(doc, 'base') && isstruct(doc.base) && isscalar(doc.base) ...
                    && isfield(doc.base, 'id')
                id = char(doc.base.id);
            end
        end

        function doc = setIdOf(doc, id)
            % setIdOf - DOC with its id set to ID, where DOC keeps it.
            %
            %   DOC = did2.document.setIdOf(DOC, ID): a FLAT document (the
            %   shape idOf reads as flat) gets top-level `id`; any other
            %   document struct gets `base.id`, as before. So a caller that
            %   re-ids a document it built never adds a `base` block to a
            %   flat one. DOC is a document struct.
            arguments
                doc (1,1) struct
                id
            end
            if ~isfield(doc, 'base') && isfield(doc, 'id')
                doc.id = id;
            else
                doc.base.id = id;
            end
        end

        function b = blockOf(doc, block)
            % blockOf - the fields of class BLOCK in a document, in either
            %   layout.
            %
            %   B = did2.document.blockOf(DOC, BLOCK) is DOC.(BLOCK) for a
            %   NESTED document that has the block (every did_v1 document,
            %   and every v2 document until did-schema switches layout), and
            %   DOC itself for a FLAT document (top-level `id` and
            %   `document_class`, no `base` block: the shape idOf reads as
            %   flat) whose class chain (document_class.class_name and its
            %   superclasses) holds BLOCK, since a flat document's fields are
            %   its top level (did-schema #414, [flat document layout is the
            %   target], Jess Haley, 2026-11-30). [] otherwise. DOC is a
            %   did2.document or a document struct. So a reader that took
            %   DOC.(BLOCK).FIELD reads blockOf(DOC, BLOCK).FIELD the same way
            %   in either layout. The public form of +build's private
            %   blockView; the DID twin of NDI-matlab's ndi.v2.blockStruct.
            %
            %   WHY BY THE DOCUMENT'S SHAPE: as idOf. On a flat schema a
            %   carried did_v1 document keeps its blocks ([no nested v2;
            %   layout switch is temporary], Jess Haley, 2026-12-01).
            if isa(doc, 'did2.document')
                doc = doc.documentProperties;
            end
            b = [];
            if ~isstruct(doc) || ~isscalar(doc)
                return;
            end
            flat = isfield(doc, 'id') && isfield(doc, 'document_class') ...
                && ~isfield(doc, 'base');
            if flat
                % the root class's block is the top level of every flat
                % document, under the root's name before the switch
                % (`base`) or after it (`document`; did-schema [flat
                % document layout is the target], Jess Haley, 2026-11-30:
                % "the root class is `document`"), whichever the chain
                % names
                if any(strcmp(block, did2.document.chainNames(doc))) ...
                        || any(strcmp(block, {'base', 'document'}))
                    b = doc;
                end
            elseif isfield(doc, block) && isstruct(doc.(block)) && isscalar(doc.(block))
                b = doc.(block);
            end
        end

        function t = entityTypeOf(doc)
            % entityTypeOf - an entity document's type term, in either
            %   layout and under either name.
            %
            %   T = did2.document.entityTypeOf(DOC) is the entity's type
            %   (an ontology term struct, {node, name}) of DOC: the
            %   top-level `entity_type` of a FLAT document (did-schema
            %   [timestamps, entity_type and text_kind], Jess Haley,
            %   2026-12-01: entity.type -> entity_type, "NDI and DID code
            %   first"), else its top-level `type` (a flat document written
            %   before the rename), else `entity.type` of a NESTED document
            %   (every v2 document while did-schema is nested). [] when DOC
            %   is not an entity (its class chain holds no `entity`) or
            %   carries no type. DOC is a did2.document or a document
            %   struct.
            %
            %   WHY BY THE DOCUMENT'S SHAPE: as idOf. Which name is read is
            %   the one the document carries, so one reader serves a
            %   database written before and after the rename.
            if isa(doc, 'did2.document')
                doc = doc.documentProperties;
            end
            t = [];
            e = did2.document.blockOf(doc, 'entity');
            if ~isstruct(e) || ~isscalar(e)
                return;
            end
            if isfield(e, 'entity_type')
                t = e.entity_type;
            elseif isfield(e, 'type')
                t = e.type;
            end
        end

        function obj = blank(className, opts)
            % blank - construct a blank v2 document of the named class.
            arguments
                className (1,:) char
                opts.SchemaCache = []
            end
            obj = did2.document();
            obj.documentProperties = did2.document.buildBlank(className, opts.SchemaCache);
        end

        function value = dotPathGet(s, fieldPath)
            arguments
                s
                fieldPath (1,:) char
            end
            if contains(fieldPath, '[*]')
                error('did2:document:arrayPathHere', ...
                    ['"%s" contains [*]; use iterate() for ' ...
                     'array-of-structure traversal.'], fieldPath);
            end
            parts = strsplit(fieldPath, '.');
            value = s;
            for k = 1:numel(parts)
                segment = parts{k};
                if ~isstruct(value) || ~isfield(value, segment)
                    error('did2:document:missingField', ...
                        'Field "%s" not present while resolving "%s".', ...
                        segment, fieldPath);
                end
                value = value.(segment);
            end
        end

        function s = dotPathSet(s, fieldPath, value)
            arguments
                s (1,1) struct
                fieldPath (1,:) char
                value
            end
            parts = strsplit(fieldPath, '.');
            s = did2.document.assignNested(s, parts, value);
        end
    end

    methods (Static, Hidden)
        function rest = classPrefixedRest(doc, fieldPath)
            % classPrefixedRest - the flat path a class-prefixed read names.
            %
            %   REST = did2.document.classPrefixedRest(DOC, FIELDPATH) returns
            %   FIELDPATH with its first segment removed ('entity.local_identifier'
            %   -> 'local_identifier') when all of these hold, else '':
            %     - DOC is a FLAT document (a struct or did2.document with a
            %       top-level `id` and `document_class` and no `base` block,
            %       the shape idOf reads as flat);
            %     - FIELDPATH has a first segment <class>, without `[*]`, and
            %       something after it;
            %     - <class> is DOC's document_class.class_name or one of its
            %       document_class.superclasses (the chain the document
            %       carries; no schema is read);
            %     - DOC has no top-level field named <class> (a flat field
            %       that shares a class's name, such as a kind cell `term` or
            %       `mass`, is read literally, as before).
            %   did2.document/get and did2.query read REST instead of
            %   FIELDPATH. A nested document (every did_v1 document, and
            %   every v2 document while did-schema is nested) gives ''.
            %
            %   [class-prefixed reads through the switch window], Decided by
            %   Jess Haley, 2026-12-03 (did-schema docs/plans/
            %   did_v2_go_forward_class_audit.md; did-schema#414): during
            %   the flat-layout switch window, get('<class>.<field>') and
            %   did2.query also read a flat document's top-level <field>
            %   when <class> is in its class chain, read-only, as
            %   [base.id read through the switch window] does for base.id.
            %   REMOVED WITH THE SWITCH (step 10). did2.database.compileQuery
            %   ('Flat') compiles the same read (classPrefixOf there).
            rest = '';
            if isa(doc, 'did2.document')
                doc = doc.documentProperties;
            end
            if ~isstruct(doc) || ~isscalar(doc) || isfield(doc, 'base') ...
                    || ~isfield(doc, 'id') || ~isfield(doc, 'document_class')
                return;
            end
            fieldPath = char(fieldPath);
            dot = find(fieldPath == '.', 1);
            if isempty(dot) || dot == 1 || dot == numel(fieldPath)
                return;
            end
            cls = fieldPath(1:dot-1);
            if any(cls == '[') || isfield(doc, cls)
                return;
            end
            if did2.document.chainHolds(doc.document_class, cls)
                rest = fieldPath(dot+1:end);
            end
        end

        function tf = chainHolds(dc, className)
            % chainHolds - is CLASSNAME the class_name of document_class DC
            %   or of one of its superclasses? (as did2.query's `isa` reads)
            tf = false;
            if ~isstruct(dc) || ~isscalar(dc)
                return;
            end
            if isfield(dc, 'class_name') && strcmp(char(dc.class_name), className)
                tf = true;
                return;
            end
            if ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
                return;
            end
            sc = dc.superclasses;
            for k = 1:numel(sc)
                if isstruct(sc)
                    entry = sc(k);
                elseif iscell(sc)
                    entry = sc{k};
                else
                    return;
                end
                if isstruct(entry) && isfield(entry, 'class_name') ...
                        && strcmp(char(entry.class_name), className)
                    tf = true;
                    return;
                end
            end
        end
    end

    methods (Static, Access = private)
        function txt = encodeWithMatrices(props, paths, pretty)
            % encodeWithMatrices - jsonencode PROPS with every non-empty value
            %   at PATHS written by nestedArrayText. Each such value is first
            %   replaced by a placeholder string, the struct is encoded, and
            %   each quoted placeholder is replaced by the array's text. A
            %   placeholder that is not found exactly once (the document's
            %   own text contains it) is lengthened and the encoding redone.
            base = 'DID2MATRIX';
            while true
                texts = {};
                p = props;
                for i = 1:numel(paths)
                    [p, texts] = did2.document.tokeniseMatrices(p, paths{i}, texts, base);
                end
                txt = jsonencode(p, 'ConvertInfAndNaN', false, 'PrettyPrint', pretty);
                if isempty(texts)
                    return;
                end
                isUnique = true;
                for k = 1:numel(texts)
                    if numel(strfind(txt, ['"' base sprintf('%dX', k) '"'])) ~= 1
                        isUnique = false;
                        break;
                    end
                end
                if isUnique
                    break;
                end
                base = [base 'Z']; %#ok<AGROW>
            end
            for k = 1:numel(texts)
                txt = strrep(txt, ['"' base sprintf('%dX', k) '"'], texts{k});
            end
        end

        function [v, texts] = tokeniseMatrices(v, path, texts, base)
            % tokeniseMatrices - replace each non-empty numeric value at PATH
            %   (field names; struct arrays and cells walked element-wise) by
            %   a placeholder, and append its array text to TEXTS.
            if isempty(path)
                if (isnumeric(v) || islogical(v)) && ~isempty(v) && isreal(v) && ~issparse(v)
                    texts{end+1} = did2.document.nestedArrayText(v);
                    v = sprintf('%s%dX', base, numel(texts));
                end
                return;
            end
            name = path{1};
            if isstruct(v)
                if ~isfield(v, name)
                    return;
                end
                % a single number in a list item's new-shape `numeric` /
                % `source_numeric` is written plain; an array keeps its
                % dimensions ([numeric shape details] (3), Jess Haley,
                % 2026-11-17, did-schema did_v2_numeric_shape_plan.md)
                plainScalar = isscalar(path) && any(strcmp(name, {'numeric', 'source_numeric'}));
                for k = 1:numel(v)
                    if plainScalar && isscalar(v(k).(name))
                        continue;
                    end
                    [sub, texts] = did2.document.tokeniseMatrices( ...
                        v(k).(name), path(2:end), texts, base);
                    v(k).(name) = sub;
                end
            elseif iscell(v)
                for k = 1:numel(v)
                    [v{k}, texts] = did2.document.tokeniseMatrices(v{k}, path, texts, base);
                end
            end
        end

        function t = nestedArrayText(x)
            % nestedArrayText - X as row-major JSON nested arrays, one level
            %   per dimension (size(X) as MATLAB reports it, so at least 2):
            %   the first index outermost, which is how jsondecode reads it.
            t = did2.document.nestDims(x, size(x));
        end

        function t = nestDims(x, sz)
            if numel(sz) == 1
                t = ['[' strjoin(did2.document.numberTexts(x), ',') ']'];
                return;
            end
            flat = reshape(x, sz(1), []);
            parts = cell(1, sz(1));
            for i = 1:sz(1)
                parts{i} = did2.document.nestDims(flat(i, :), sz(2:end));
            end
            t = ['[' strjoin(parts, ',') ']'];
        end

        function c = numberTexts(x)
            % numberTexts - each element of X as JSON number text: the
            %   shortest of 15/16/17 significant digits that reads back to the
            %   same double; NaN / Infinity / -Infinity when not finite, as
            %   jsonencode(..., 'ConvertInfAndNaN', false) spells them (toJSON);
            %   true/false for a logical.
            x = reshape(x, 1, []);
            if islogical(x)
                c = cell(1, numel(x));
                c(x) = {'true'};
                c(~x) = {'false'};
                return;
            end
            x = double(x);
            c = cellstr(compose('%.15g', x));
            for digits = [16 17]
                bad = str2double(c) ~= x & isfinite(x);
                if ~any(bad)
                    break;
                end
                c(bad) = cellstr(compose(sprintf('%%.%dg', digits), x(bad)));
            end
            c(isnan(x)) = {'NaN'};
            c(x == Inf) = {'Infinity'};
            c(x == -Inf) = {'-Infinity'};
        end

        function out = parseJSONText(jsonText)
            text = char(jsonText);
            out = jsondecode(text);
            if ~isstruct(out)
                error('did2:document:jsonNotObject', ...
                    'Top-level JSON value must be an object, got %s.', class(out));
            end
        end

        function s = assignNested(s, parts, value)
            head = parts{1};
            if isscalar(parts)
                s.(head) = value;
                return;
            end
            if isfield(s, head) && isstruct(s.(head))
                inner = s.(head);
            else
                inner = struct();
            end
            s.(head) = did2.document.assignNested(inner, parts(2:end), value);
        end

        function s = mergeStruct(base, overlay)
            s = base;
            if ~isstruct(overlay)
                return;
            end
            f = fieldnames(overlay);
            for k = 1:numel(f)
                name = f{k};
                if isfield(s, name) && isstruct(s.(name)) && isstruct(overlay.(name))
                    s.(name) = did2.document.mergeStruct(s.(name), overlay.(name));
                else
                    s.(name) = overlay.(name);
                end
            end
        end

        function names = chainNames(s)
            % the class and superclass names a document struct declares
            names = {};
            dc = s.document_class;
            if ~isstruct(dc) || ~isscalar(dc)
                return;
            end
            if isfield(dc, 'class_name')
                names{end+1} = char(dc.class_name);
            end
            if ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
                return;
            end
            sc = dc.superclasses;
            if iscell(sc)
                items = sc(:)';
            else
                items = num2cell(sc(:)');
            end
            for k = 1:numel(items)
                e = items{k};
                if isstruct(e) && isfield(e, 'class_name')
                    names{end+1} = char(e.class_name); %#ok<AGROW>
                end
            end
        end

        function s = buildBlank(className, cacheOverride)
            if nargin < 2
                cacheOverride = [];
            end
            if isempty(cacheOverride)
                cache = did2.schema.cache.shared();
            else
                cache = cacheOverride;
            end
            s = cache.buildBlankDocument(className);
        end
    end

    methods (Access = private)
        function paths = matrixPaths(obj, override)
            % matrixPaths - the document's `matrix` field paths, or {} when no
            %   schema can say (see toJSON).
            paths = {};
            try
                if ~isempty(override)
                    cache = override;
                elseif ~isempty(obj.validatedCacheHandle)
                    cache = obj.validatedCacheHandle;
                else
                    cache = obj.resolveSchemaCache([]);
                end
                if ismethod(cache, 'matrixFieldPaths')
                    paths = cache.matrixFieldPaths(obj.documentProperties);
                end
            catch
                % No schema to ask (no schema path, an unreadable class):
                % plain jsonencode, the writer's behaviour before matrices.
                paths = {};
            end
        end

        function cache = resolveSchemaCache(obj, override)
            if ~isempty(override)
                cache = override;
                return;
            end
            if isempty(obj.schemaCacheHandle)
                obj.schemaCacheHandle = did2.schema.cache.shared();
            end
            cache = obj.schemaCacheHandle;
        end
    end
end
