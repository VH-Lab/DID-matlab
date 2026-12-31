% +BUILD  Build V_eta documents that are right by construction.
%
%   Every function here reads the shapes it builds from the schema the
%   did2.schema.cache has loaded (DID_SCHEMA_PATH) -- field lists, nested
%   layouts, block placement, edge names, enums and rules -- so nothing about a
%   class's shape is written into the builder, and a schema change is picked up
%   without editing it. Anything the schema does not declare is an error, and
%   optional fields that are not given are left OUT (never filled with blanks).
%
%   The target is V_eta: the JSON under did-schema schemas/V_eta, edited
%   directly since did-schema deleted tools/build_v_eta.py (2026-10-21).
%
%   Documents
%     document               any class: fields routed to blocks, edges and files
%                            checked, schema rules checked, then validateDocument
%     statement              an observation / assertion / manipulation /
%                            calculation (the direction class, with its value
%                            kind as 'ValueKind') about an entity, by its
%                            `entity_id` edge
%     sampledBody            the byte array holding a statement's value
%     opaqueBody             bytes in a named container format
%     timeReference          the time model's one time (did-schema #306,
%                            #449), only on a schema that declares it
%     timeValue              a time's value {start, end}, each end a `time`
%                            or `datetime` cell with its own approximate,
%                            tolerance and source record where the schema
%                            declares them; for timeReference, or an
%                            interaction's or a directed relation's
%                            inline time
%     timeSlots              the slots the loaded schema declares on a
%                            time's start or end cell ([a time's start and
%                            end are time or datetime cells])
%     directedRelation       child <relation> parent, with one time: shared
%                            or inline ([a relation carries its own time])
%     pipelineMembership     a pipeline's programs `member of` it, ordered
%                            from 0 ([pipeline steps use member of])
%     method                 a named, shared method: {term, parameters} with an
%                            id of its own (`method_parameters` before #88)
%     undirectedRelation     a symmetric relation between two ends (relata):
%                            entities, statements or standalone values
%     superclasses           a class's document_class.superclasses list, for a
%                            migrator that writes a document's header itself
%
%   Parts of documents
%     valueCell              a data_type's `value` cells (volts, seconds, count, ...),
%                            with its `aggregate` and `statistics` where the
%                            schema declares them
%     statistic              one `statistics` entry of a quantity value (a
%                            standard deviation, a sample size, ...)
%     dimension              one axis of a value's array (`dimensions` entry;
%                            `keys` until did-schema data_body AMENDMENT 6)
%     covariate              what is known along one or more dimensions
%                            (`covariates` entry): origin+spacing, quantity,
%                            count, term, text, logical, matrix or document
%     condition              one whole-statement qualifier (`conditions` entry)
%     parameter              one algorithm setting (a `method.parameters` entry);
%                            the same entry as a condition: one `term`,
%                            `quantity`, `count`, `text` or `matrix` (a
%                            numeric array as one value, did-schema #88)
%     fitEntry               one model fit (`model_fit` entry)
%     term, label            an ontology term; a term known only by name
%     list                   join separately built entries into one array
%     composite              the general form: any nested structure a class declares
%     gapPath                a 'Gaps' field path as did2.build names it on the
%                            loaded schema (nested as given; flat, the cell
%                            named for its kind, on a flat schema)
%     datumType              a MATLAB / source type name -> `datum_type`
%     compression            a body's `compression`, in the form the schema
%                            declares: a codec name (char), or the {term,
%                            parameters} block ([compression block and empty
%                            levels], Jess Haley, 2026-10-26)
%     compressionCodec       read `compression` in either shape: the codec's
%                            spelling and its settings
%     compressionBlockDeclared  does the schema declare the block?
%     relatumIds             read an undirected_relation's ends, its
%                            `relatum_id` edges ([undirected ends are
%                            relata], 2026-11-01)
%     numericShape           which numeric shape the builders write: 'new'
%                            (default) or 'old' ([one shape for measured
%                            numbers], Jess Haley, 2026-11-17, did-schema
%                            did_v2_numeric_shape_plan.md); every builder and
%                            the validator read both (step 1 of its section 9)
%     numericItem            a list item a caller assembled by hand in the
%                            old numeric shape (quantity, matrix,
%                            origin/spacing blocks), in that shape
%     sourceNumericField     a value cell's source field: source_numeric
%                            (new shape) or source_value (old)

%   Checks across documents
%     checkDoseIngredients   a dose's ingredient_id edges are among its
%                            formulation's (rule ingredient_in_formulation)
%     checkMethodSharedAndOwn  an inline method beside method_id shares no
%                            parameter variable with the shared method (rule
%                            method_shared_and_own)
%     checkRelationEndpoints  a relation's child and parent (or relata)
%                            have types its relation_bindings row allows
%                            (strictMode RelationEndpointTypes, armed by
%                            default; VH-Lab/DID-matlab#642); run by
%                            directedRelation / undirectedRelation when
%                            given 'Endpoints'
%     checkPipelineMembers   a software parent's `member of` members are
%                            software, ordered 0..N-1 ([pipeline order
%                            counts from 0])
%     datetimeReading        a time model date reading (`datetime`, ISO
%                            8601, optional named `zone`): its precision, its
%                            first and last second, whether it is an instant,
%                            and its datenum ([a date reading is an ISO
%                            date-time, zone only when known])
%     checkTimeOrigins       a time's origin chain does not loop, a relative
%                            reading from an epoch or device names its clock's
%                            owner, and a reading's frame is not a group
%                            (rules origin_acyclic, relative_reading_owner,
%                            reading_one_epoch_frame; [time combinations
%                            refused by rule])
%     checkFitSymbolsNamed   a fit with an equation names every coefficient
%                            and constraint by a symbol, unique within the fit
%                            (rule fit_symbols_named, name Proposed; [a fit
%                            with an equation names every symbol])
%     checkSoftwareMatch     a statement's software and its shared method's
%                            software name the same program, versions free
%                            to differ; WARNS (did2:build:softwareDiffers),
%                            never refuses ([two software links]);
%                            did2.build.document runs it on an interaction
%                            given 'Documents' or 'Database'
%
%   Checks beyond per-field types (the list lives in private/checkRules.m):
%     the schema's own `rules` (data_type_when_bytes, clock_with_start,
%     end_consistent, value_inline_or_body, ingredients_or_product,
%     ingredients_match_edges, method_shared_and_own,
%     assertion_no_time_dimension, datum_order_multidimensional,
%     fit_metric_unit, fixed_unit (a field's declared `fixed_unit` against
%     the units of the axis it is read along: [fixed units are
%     machine-readable]), fit_symbols_named, and the time-model rules absolute_reading_no_origin,
%     reading_one_epoch_frame, reading_end_not_before_start, origin_acyclic,
%     time_shared_or_inline, assertion_no_time, relative_reading_owner (its
%     origin is another document, see checkTimeOrigins), and one_kind_cell
%     (one value cell, the kind's own: [a quantity cell is named for its
%     kind]); the `dimensions` / `covariates` rules are checked by
%     the builder's own dimension and covariate checks whether or not the
%     schema names them; ingredient_in_formulation is known but needs the
%     formulation, see checkDoseIngredients) -- an UNKNOWN rule is an error,
%     not a skip; `require_inherited`; conditions carry one value; variables are
%     unique across covariates and conditions; parameters carry one form and
%     are unique; beside a `method_id` edge an inline `method` has no term
%     (never both, on a schema without method_shared_and_own); a covariate runs along existing dimensions and its shape matches
%     their extents; a multi-dimension array names datum_order; a condition
%     whose variable has a did-schema `condition_bindings` row for a class in
%     the chain carries the row's value form, stands beside the condition its
%     requires_condition names, is given when its row is `required` and that
%     condition is and the document meets the row's `required_when` (a
%     field's term node, e.g. `variable` EMPTY:0000548, did-schema#653), and
%     takes its term from the row's closed list (on a
%     document matching the row's `values_when`, e.g. a redundant body)
%     (condition_binding, did2.schema.conditionBindingProblems;
%     did-schema#628, did-schema#643).
%   And every ontology term in a vocabulary slot (a variable, method, unit,
%   condition, parameter, dimension or covariate) and every value term (term.value, a
%   chemical's substance) must be in the schema's term registry (tenet T19;
%   strictMode 'TermRegistry', armed): did2:build:unregisteredTerm. A field
%   whose binding is a closed (`required`) value list is governed by that list
%   instead (BindingConformance); a `preferred` list is open, so its term is
%   checked like any other (VH-Lab/DID-matlab#788). A model
%   fit's variable, coefficient and constraint names are the fit's own
%   symbols and are not checked ([unbound term fields sorted], [tuning fit coefficients named
%   by symbol]).
%   unregisteredTerms collects them instead, so one run can list them all.
%
%   A class the schema's class_disposition_meta.json lists as retired takes no
%   new document (Jess Haley, 2026-10-24, [V2 builder refuses retired];
%   strictMode 'RetiredClasses', armed, during migration too):
%   did2:build:retiredClass, naming the replacement and the decision. A schema
%   without that file refuses nothing.
%
%   Not checked here: the binding constraint (T8) -- that is
%   did2.schema.cache's strictMode('BindingConformance'), armed by default -- and
%   batch checks that need other documents (an edge's referent existing, family
%   uniqueness by clock, `standalone_value`).
%
%   Example
%     sid = session.id();
%     ref = did2.convert.epochTime(epochId, 'dev_local_time', 0, 60, 'SessionId', sid);
%     obs = did2.build.statement('observation', subjectId, 'voltage', [], ...
%         'ValueKind', 'voltage', 'DataBody', true, 'DatumType', did2.build.datumType('int16'), ...
%         'TimeReferenceIds', {ref.base.id}, 'SessionId', sid);
%     body = did2.build.sampledBody(obs.base.id, did2.build.list( ...
%             did2.build.dimension('time', 1800000), did2.build.dimension('channel', 32)), ...
%         'Covariates', did2.build.list( ...
%             did2.build.covariate('time', 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 1/30000), ...
%             did2.build.covariate('channel', 1, 'Count', 1:32)), ...
%         'DatumOrder', 'F', 'ByteOrder', 'little', 'SessionId', sid);
