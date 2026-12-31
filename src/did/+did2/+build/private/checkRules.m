function checkRules(cache, className, doc, chain, written)
%CHECKRULES The cross-field checks a per-field check cannot make.
%
%   checkRules(CACHE, CLASSNAME, DOC, CHAIN) raises did2:build:ruleViolated when DOC
%   breaks one of them. Two kinds, both listed here so a reader has one place
%   to look:
%
%   DOC is FLAT: the document as did2.build.document writes it (did-schema
%   #414; [flat document layout is the target], Jess Haley, 2026-11-30), its
%   fields at the top level beside the envelope, read through
%   did2.build.document's ruleView, which names the value cell `value` (and
%   `external` `data_body`) for the rules below. The rules read the flat
%   document, not the builder's per-class blocks (did-schema#569; [no nested
%   v2 governs stored documents], Jess Haley, 2026-12-15). A field a rule
%   reads only on some classes (a `data` or `acquisition_epoch` document's
%   `dimensions` and `covariates`, a standalone `method`'s `parameters`) is
%   read when CHAIN holds that class.
%
%   checkRules(CACHE, CLASSNAME, DOC, CHAIN, WRITTEN) also gives the document
%   as it is written, before ruleView renamed its cells; WRITTEN is DOC when
%   not given. one_kind_cell reads it (it is about the cell's own name), and
%   the migration report's gaps are read from it: they are filed under the
%   written document's id and in its field paths (did2.build.gapPath).
%
%   1. THE SCHEMA'S OWN `rules`, read from every class in the chain. Each rule
%      the builder can check is implemented below BY NAME. A rule name the
%      builder does not know is an ERROR (did2:build:unknownRule), not a skip:
%      a builder that silently ignores a new rule would emit documents it has
%      not checked while appearing to have checked them.
%
%      The data_body AMENDMENT 6 rules (covariate_one_value_form,
%      covariate_along, covariate_single_dimension_forms, covariate_cyclic,
%      dimension_chunk_sampled_only, covariate_shape, variable_once) are
%      checked in part 2 by checkDimensionsCovariates, for every document,
%      under those names. covariate_shape and variable_once were builder-only
%      checks until did-schema named them schema rules (Jess Haley 2026-10-22
%      [covariate rules named], 6.1a); their names were already the schema's.
%      covariate_cyclic: `cyclic` only on an `origin`+`spacing` or a
%      `quantity` covariate along one dimension (Jess Haley 2026-10-22
%      [covariate details], 5.1a; numeric `count` and `matrix` before).
%      dimension_chunk_sampled_only also refuses a `chunk` on an
%      acquisition_epoch's dimensions ([covariate details], 5.3a).
%      A `key` covariate's `index` (Jess Haley, 2026-11-01, "2. Ok",
%      did-schema did_v2_go_forward_class_audit.md [key covariate index]) is
%      checked under the same two names: covariate_one_value_form (`index`
%      only beside `key`) and covariate_shape (one 0-based entry number,
%      an integer >= 0, per position of the key's dimension). Whether each
%      entry exists in the keyed document is a batch check, as the keyed
%      document's length is.
%
%      The 2026-10-22 tenet-audit rules (did-schema #88, Jess Haley):
%        method_shared_and_own        [method shared plus own]: beside a
%                                     `method_id`, the inline method's term is
%                                     empty (the shared-variable half is
%                                     did2.build.checkMethodSharedAndOwn);
%                                     replaces parameters_not_both
%        assertion_no_time_dimension  [rules and clock_alignment tenet]: no
%                                     time dimension or time covariate on an
%                                     assertion
%        datum_order_multidimensional [covariate rules named] 6.3a: part 2
%        fit_metric_unit              [calculator units]: a fit's independent
%                                     variable and the curve's covariate along
%                                     it agree on the unit
%
%      fixed_unit ([fixed units are machine-readable], Jess Haley,
%      2026-12-27, did-schema did_v2_go_forward_class_audit.md: "each
%      fixed-unit field of the named calculators (today only "Unit: ..." in
%      its description) gets a machine-readable unit the builder checks";
%      VH-Lab/DID-matlab#744, Waltham-Data-Science/did-schema#660; the rule
%      NAME and the attribute's form are the builder's): a field declaration
%      may carry `fixed_unit`, the term {node, name} its number is always in
%      (degree, hertz, cycles per degree, one). The number carries no unit of
%      its own, so what one document can show is the unit of the axis it is
%      read along: a filled fixed-unit field inside a fit entry (an entry
%      holding `independent_variables`) is checked against that fit's
%      independent variables, any other against the document's covariates.
%      A stated unit of the SAME KIND as the fixed unit (both convert,
%      through did2.convert.toCanonical, to one canonical unit) must be the
%      fixed unit itself: a temporal frequency preference fixed in hertz
%      beside a covariate in kilohertz is refused. A unit of another kind
%      (a time axis beside a frequency) is not compared, nor is a fixed
%      unit the term registry cannot convert (one with no node yet, an
%      octave), nor a dimensionless one (canonical om:one: a p-value or an
%      index is not read along an axis). A `fixed_unit` that is not a term,
%      or on a field with fields of its own, is did2:build:badSchema. It
%      lands here before did-schema declares it on the named calculators
%      (siblings first).
%
%      fit_symbols_named (Decided by Jess Haley, 2026-12-03, did-schema
%      did_v2_go_forward_class_audit.md [a fit with an equation names every
%      symbol], S1; the rule NAME is Proposed (not decided)): a fit whose
%      `equation` is filled in gives every coefficient and constraint a
%      `symbol`, unique within the fit (did2.build.checkFitSymbolsNamed). It
%      lands here before did-schema declares it on model_fit, tuning_curve and
%      contrast_sensitivity (siblings first); no class declares it yet.
%
%      The time-model rules (Decided by Jess Haley, 2026-11-30 [time
%      combinations refused by rule], did-schema
%      did_v2_go_forward_class_audit.md; design in did-schema #306). They land
%      here before did-schema declares them on the new `time_reference` class
%      and on `interaction` / `assertion` (siblings first). A TIME is either
%      the document's own (a block holding `value` with `start` / `end`: a
%      shared `time_reference` document) or inline, the struct
%      `time_reference` in a block (an interaction's own moment; [shared time
%      for a moment in its own right]). Its edges are the document's:
%      `frame_id` (one or more), `origin_id`, `clock_owner_id`. A reading is
%      `value.start` and `value.end` ([time fields are value start and end],
%      2026-12-01), each a cell: a DATE cell carries `datetime` (ISO 8601 to
%      microseconds; an instant with `Z` or a named `zone`, local wall-clock
%      time without one: [a date reading is an ISO date-time, zone only when
%      known]), a RELATIVE cell carries `seconds` ([time readings have no
%      clock term]). Field names are read in private/timeReading and
%      did2.build.datetimeReading.
%        absolute_reading_no_origin   a date reading counts from nothing: no
%                                     `origin_id` beside a `datetime`
%        relative_reading_owner       a relative reading whose origin (the
%                                     `origin_id`, else the one `frame_id`) is
%                                     an epoch or a device names the clock's
%                                     owner (`clock_owner_id`). The origin is
%                                     another document, so it is KNOWN here and
%                                     checked by did2.build.checkTimeOrigins
%        reading_one_epoch_frame      no reading on a time whose frame lists
%                                     several epochs: more than one `frame_id`
%                                     here; a frame that is a group entity in
%                                     did2.build.checkTimeOrigins
%        reading_end_not_before_start `value.end` is not before
%                                     `value.start`; ends are inclusive, so
%                                     end == start is allowed ([interval ends
%                                     are inclusive]); a date's end covers its
%                                     last unit at its precision. Two dates
%                                     are compared only when both are
%                                     instants or both are local time
%        origin_acyclic               `origin_id` chains do not loop: an
%                                     `origin_id` naming the document itself
%                                     here; a longer loop in
%                                     did2.build.checkTimeOrigins
%        time_shared_or_inline        an interaction's (or a directed
%                                     relation's) time is shared
%                                     (`time_reference_id`) or inline
%                                     (`time_reference`), never both
%        assertion_no_time            an assertion carries no time: no
%                                     `time_reference_id`, no inline
%                                     `time_reference`, no reading
%        interaction_has_time         an interaction has a time: a shared
%                                     one (`time_reference_id`) or an
%                                     inline `time_reference` (Decided by
%                                     Jess Haley, 2026-12-02 [an
%                                     interaction has a time]; once the
%                                     shared edge is optional, nothing
%                                     else refuses neither); an inline
%                                     time names its frame (`frame_id`)
%                                     unless its reading is a date
%                                     (`datetime`) (Decided by Jess Haley,
%                                     2026-12-27 [every time names its
%                                     frame]; VH-Lab/DID-matlab#742). A
%                                     shared time's frame is on the shared
%                                     `time_reference` document, checked
%                                     there by time_names_frame_unless_date
%        time_names_frame_unless_date
%                                     a time names its frame (`frame_id`)
%                                     unless its reading is a date: every
%                                     `value.start` / `value.end` given is
%                                     a `datetime` cell (a calendar date or
%                                     date-time, with or without a zone). On
%                                     a `time_reference` document the time
%                                     is the document itself (a time with
%                                     no reading is refused with no frame);
%                                     on any other class it is the
%                                     document's inline `time_reference`,
%                                     when it has one: a document with no
%                                     inline time passes (a timeless
%                                     relation; a shared time is checked on
%                                     its own document). Decided by Jess
%                                     Haley, 2026-12-27 [every time names
%                                     its frame] (the `time_reference`
%                                     half) and 2026-12-29 [a relation's
%                                     time names its frame] (a directed
%                                     relation's inline time); the rule
%                                     NAME is the builder's
%                                     (VH-Lab/DID-matlab#742,
%                                     Waltham-Data-Science/did-schema#656).
%                                     It lands here before did-schema
%                                     declares it on `time_reference` and
%                                     `directed_relation` (siblings first)
%        origin_relation_with_frame_or_origin
%                                     a time with a `frame_id` or an
%                                     `origin_id` states its
%                                     `origin_relation`; a time with
%                                     neither states none (Decided by Jess
%                                     Haley, 2026-12-02 [a bare date-time
%                                     has no frame and no origin relation],
%                                     amending [a time states its relation
%                                     to its origin])
%
%      The kind-cell rule (Decided by Jess Haley, 2026-12-02 [a quantity cell
%      is named for its kind], did-schema did_v2_go_forward_class_audit.md:
%      "exactly one kind cell per statement, matching its value-kind
%      superclass (a rule)"). It lands here before did-schema declares it
%      (siblings first; did-schema #469). Its name is Proposed (not decided).
%        one_kind_cell                the document holds one value cell,
%                                     under the name the schema gives the
%                                     cell of its value kind (the kind its
%                                     superclasses list, or the kind its own
%                                     chain holds: did2.schema.cache/
%                                     valueCellField): no field named
%                                     for another value kind, and no second
%                                     cell. A cell that is absent because
%                                     the value is in data bodies (`external`
%                                     true) or in a shared value document
%                                     (`value_id`) is not a second cell;
%                                     whether the value is somewhere is
%                                     value_inline_or_body's question
%
%      BOTH NUMERIC SHAPES are read ([one shape for measured numbers], Jess
%      Haley, 2026-11-17, did-schema did_v2_numeric_shape_plan.md, step 1 of
%      its section 9): a covariate, condition or parameter may carry the new
%      flat `numeric` form (counted as one value form beside the old
%      `quantity` and `matrix`) or the new flat origin + spacing; an entry
%      carrying a field only the new shape has is also checked against the
%      plan's section 6 "New" rules (newShapeFields), under the rule name of
%      its kind (covariate_one_value_form, conditions_one_value,
%      parameter_one_form).
%
%   2. BUILDER CHECKS that the schema states only in a field's documentation
%      (not as a machine-readable rule). Each cites where it is stated:
%        conditions_one_value     statement.conditions: "{variable, unit,
%                                 source_unit, approximate} plus exactly ONE
%                                 value form", holding one value; a
%                                 quantity whose canonical `value` is
%                                 absent holds one when it keeps its
%                                 source_value and the run's migration
%                                 report lists the canonical as a gap
%                                 ([canonical absent only as needs
%                                 info], [gap accepted when the report
%                                 lists it])
%        variable_once            (a schema rule since 2026-10-22, part 1
%                                 above; checked here) did-schema data_body
%                                 AMENDMENT 6: "A variable appears at most
%                                 once across a statement's conditions, its
%                                 value's covariates, and any one of its
%                                 bodies' covariates" -- per document, its
%                                 conditions and covariates. RELAXED for
%                                 covariates (Jess Haley, 2026-11-01, "Yes,
%                                 relax it", did-schema
%                                 did_v2_data_body_model_plan.md [covariate
%                                 variable may repeat]): two covariates may
%                                 share a variable when they differ in
%                                 `along` or in `key` (the `key_id` entry
%                                 they index);
%                                 a condition's variable still appears
%                                 nowhere else
%        parameter_one_form       interaction.method.parameters (and the
%                                 standalone method's): the same entry --
%                                 exactly one of `term`, `quantity`, `count`,
%                                 `text`, `matrix` (`method_parameters`
%                                 before #88; `matrix` since #88, data_body
%                                 AMENDMENT 4, where the whole array is ONE
%                                 value)
%        parameter_variable_once  method.parameters: variable "UNIQUE within
%                                 the list"
%        parameters_not_both      interaction.method: "A statement carries
%                                 the inline `method` block OR this edge
%                                 [method_id], NEVER BOTH" (before #88:
%                                 inline `method_parameters` OR
%                                 `method_parameters_id`); only on a schema that
%                                 does not declare method_shared_and_own
%        covariate_shape          (a schema rule since 2026-10-22, part 1
%                                 above; checked here) AMENDMENT 6: "Shape: the extents of the
%                                 `along` dimensions, in that order; for
%                                 `matrix`, those extents followed by the
%                                 array's own shape" (was key_n_matches)
%        datum_order_multidimensional  datum_order (on `data` since did-schema
%                                 #88, on sampled_body before): required on a
%                                 sampled_body of more than one dimension;
%                                 left empty with one or none once the schema
%                                 names the rule (was datum_order_multidimension,
%                                 datum_order_multikey before)
%        require_inherited        a class's `require_inherited` list: an
%                                 inherited optional field or edge the class
%                                 makes required
%   The one-canonical-slot rules (Decided by Jess Haley, 2026-11-17 [one
%   shape for measured numbers], did-schema did_v2_numeric_shape_plan.md:
%   "Kept: concentration: exactly one canonical field filled"; the rule NAMES
%   are Proposed (not decided)). They land here before did-schema declares
%   them on concentration, dose and formulation (siblings first):
%        one_canonical_slot       no cell in the document's value fills more
%                                 than one canonical slot of a several-slot
%                                 cell: one of a value class whose
%                                 `canonical` list has more than one entry
%                                 (did-schema concentration.json, gain.json)
%                                 or an amount per body mass (grams_per_gram,
%                                 liters_per_gram, moles_per_gram). A cell
%                                 that fills none is the canonical check's
%                                 (did2.schema.cache: absent only when the
%                                 migration report lists the gap), so the
%                                 two together make "exactly one"
%        osmolarity_osmolar_slot  a formulation's `osmolarity` fills only
%                                 the `osmolar` slot of its concentration
%                                 cell (did-schema formulation.json: "the
%                                 finished mixture's osmolarity (the
%                                 `osmolar` slot)")
%
%   receptive_field_planes (Decided by Jess Haley, 2026-12-16 [receptive
%   field result declared], did-schema did_v2_go_forward_class_audit.md,
%   did-schema#591; the rule NAME is the builder's): a
%   receptive_field_calculation states one of its two result planes
%   (`variable` the spike-triggered average or the null cumulative
%   probability) with its value in bodies; each plane's sampled_body has the
%   dimensions Y-Coordinate, X-Coordinate, delay. The statement half is
%   checked here; the body half is did2.build.checkReceptiveFieldPlanes(
%   statement, bodies), run by the caller holding both. It lands here before
%   did-schema declares it on receptive_field_calculation (siblings first).
%
%   clock_owner_with_inline_time (the rule NAME is Proposed (not decided)):
%   an interaction's `clock_owner_id` is "for an inline `time_reference`
%   only" (did-schema interaction.json, [frame lives on the time]: an inline
%   time carries its own edges; a shared time's owner is on the shared
%   `time_reference` document). An interaction naming a `clock_owner_id`
%   with no inline time is refused. It lands here before did-schema declares
%   it on `interaction` (siblings first).
%
%   A directed relation's inline time (Decided by Jess Haley, 2026-12-27 [a
%   relation carries its own time]: "a `directed_relation` can carry an
%   inline time as an interaction does"; did-schema#677) is read by the
%   same time-model rules: private/timeReading reads a relation's inline
%   `time_reference` and its `frame_id` / `origin_id` / `clock_owner_id`
%   edges as it reads an interaction's, and the two rules whose messages
%   named "the interaction" (time_shared_or_inline,
%   clock_owner_with_inline_time) name the document's class. They are
%   confirmed on a directed_relation document (tests testBuildRelationTimeRules)
%   before did-schema declares them on `directed_relation` (siblings first;
%   Waltham-Data-Science/did-schema#652). interaction_has_time and
%   assertion_no_time are not for relations: a relation may be timeless.
%   A relation's inline time, when it has one, names its frame unless it is
%   a date: time_names_frame_unless_date (part 1 above; Decided by Jess
%   Haley, 2026-12-29 [a relation's time names its frame]).
%
%   byte_order_multibyte (Decided by Jess Haley, 2026-12-27 [one consistency
%   batch], did-schema did_v2_go_forward_class_audit.md, the 2026-12-27 v2
%   schema review's D10; VH-Lab/DID-matlab#750): a sampled_body whose owner's
%   `data_type` is multi-byte states `byte_order`. The type is on the owner,
%   not the body, so nothing is checked per body here; the rule is KNOWN (a
%   schema that declares it builds) and the pair is checked by
%   did2.build.checkByteOrderMultibyte(owner, bodies), run by a caller
%   holding both. It lands here before did-schema declares it on sampled_body
%   (siblings first). A multi-byte body whose source never states its byte
%   order passes when the run's migration report lists `byte_order` as a gap
%   of the body ([an unstated byte order is a gap], Jess Haley, 2026-12-28);
%   a one-byte body that gives one is refused once the schema declares the
%   rule.
%
%   (Schema rules ingredients_match_edges and ingredient_in_formulation, did-schema
%   dose.json 2026-10-21: the first is checked; the second needs the formulation
%   document and is left to a batch check, by name.)
%        value_in_set             binding_registry_meta.json: a variable whose
%                                 row lists `values` takes its term value
%                                 from that closed list (Jess Haley,
%                                 2026-10-21); did2:build:valueOutsideSet,
%                                 armed with strictMode('TermRegistry')
%        condition_binding        binding_registry_meta.json
%                                 `condition_bindings` (did-schema#628;
%                                 [the pyramid reduction terms], Jess Haley,
%                                 2026-12-22; the name is the builder's): a
%                                 condition whose variable has a row for a
%                                 class in the chain carries the row's
%                                 value_form (a count one whole number >= 0),
%                                 stands beside its requires_condition, is
%                                 given when the row is `required` and its
%                                 requires_condition is (did-schema#643) and
%                                 the document meets its `required_when`
%                                 (a field's term node, e.g. `variable`
%                                 EMPTY:0000548; did-schema#653), and
%                                 takes its term from the row's `values`
%                                 (only on a document whose field matches
%                                 the row's `values_when`, e.g. a redundant
%                                 body)
%                                 (did2:build:valueOutsideSet, armed with
%                                 strictMode('TermRegistry')); the form and
%                                 requires_condition are armed with
%                                 strictMode('BindingConformance')
%                                 (did2.schema.conditionBindingProblems)

arguments
    cache (1,1) did2.schema.cache
    className {mustBeText}
    doc (1,1) struct
    chain = {}
    written = []
end

if isempty(chain)
    chain = cache.classChain(className);
end
chain = cellstr(chain);
if isempty(written)
    written = doc;
end
% the fields `dimensions` / `covariates` of AMENDMENT 6 are read on a document
% whose chain holds `data` (and every value class under it) or
% `acquisition_epoch`; coordinate_system has its own, unrelated list of axes
a6 = any(ismember(chain, {'data', 'acquisition_epoch'}));
edgeNames = {};
if isfield(doc, 'depends_on') && ~isempty(doc.depends_on)
    edgeNames = {doc.depends_on.name};
end
fixedUnitChecked = false;   % fixed_unit reads the whole chain once

% ---- 1. the schema's rules ------------------------------------------------
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'rules') || isempty(s.rules)
        continue;
    end
    rules = asDefs(s.rules);
    for r = 1:numel(rules)
        ruleName = char(rules{r}.name);
        switch ruleName
            case {'covariate_one_value_form', 'covariate_along', ...
                    'covariate_single_dimension_forms', 'covariate_cyclic', ...
                    'dimension_chunk_sampled_only', 'covariate_shape', ...
                    'variable_once'}
                % did-schema data_body AMENDMENT 6 (Jess Haley, 2026-10-22
                % [covariates]). Every rule on `dimensions` / `covariates`
                % is checked, whether or not the schema names it, by
                % checkDimensionsCovariates below (part 2), so a schema
                % that names one adds no second check here.
                continue;
            case {'datum_type_when_bytes', 'data_type_when_bytes'}
                % `data_type_when_bytes` since 2026-10-08 (the field renamed).
                % Jess Haley, 2026-10-21 (did-schema data_body AMENDMENT 5):
                % `data_type` is required only when the bytes are a PLAIN
                % ARRAY -- a sampled_body, or an untyped inline array; an
                % opaque_body's `format` term is the encoding, so
                % `data_body: true` alone no longer demands it. A body's kind
                % is not visible on its owner, so the sampled_body half is a
                % batch check; the part a per-document check can see is an
                % inline value given as a bare numeric or text array, which
                % no declared cell is.
                f = strrep(ruleName, '_when_bytes', '');
                v = fieldOf(doc, 'value');
                if (isnumeric(v) || ischar(v) || isstring(v)) && ~isAbsent(v) ...
                        && isAbsent(fieldOf(doc, f))
                    violated(ruleName, className, ...
                        sprintf('`value` is a bare array the schema does not type, so `%s` must be given.', f));
                end
            case 'clock_with_start'
                % an offset -- a start or an end -- means nothing until its
                % clock is named
                v = fieldOf(doc, 'value');
                hasOffset = isstruct(v) && ((isfield(v, 'start') && ~isAbsent(v.start)) ...
                    || (isfield(v, 'end') && ~isAbsent(v.end)));
                if hasOffset && (~isfield(v, 'clock') || isAbsent(v.clock))
                    violated(ruleName, className, ...
                        '`value.start` or `value.end` is given, so `value.clock` must be too.');
                end
            case 'end_consistent'
                endConsistent(fieldOf(doc, 'value'), ruleName, className);
            case 'value_inline_or_body'
                % did-schema data_body AMENDMENT 5 (Jess Haley, 2026-10-21;
                % decided, not signed): a value is inline (`value` filled) or
                % in data bodies (`data_body` true), never neither. It
                % replaces the required `value` of term, date, logical,
                % polynomial, model_fit, tuning_curve, contrast_sensitivity,
                % harmonic_component and receptive_field. CLARIFICATION
                % (Jess Haley, 2026-10-21): a statement may also take its
                % value from a shared value document through a non-empty
                % `value_id` edge (did-schema statement.json); the shared
                % document itself is inline or in bodies.
                % [formulation amount needs info] (Jess Haley, 2026-10-31,
                % did-schema did_v2_go_forward_class_audit.md; docs/V2_PLAN.md
                % G67 (a)): a blank `value` is also accepted when the run's
                % migration report lists it, or a field within it
                % (<block>.value...), as a gap ([gap accepted when the report
                % lists it], 2026-11-01): a fact the source never stated, such
                % as a formulation in which no ingredient states an amount.
                if ~isTrue(fieldOf(doc, 'data_body')) ...
                        && isBlankValue(fieldOf(doc, 'value')) ...
                        && ~hasEdge(doc, 'value_id') ...
                        && ~did2.schema.reportedGapNamesValue(written)
                    violated(ruleName, className, ...
                        ['`value` is empty, `data_body` is not true and ' ...
                         'the migration report lists no gap for it: the value is neither ' ...
                         'inline nor in data bodies.']);
                end
            case 'ingredients_or_product'
                % A statement whose value kind is `formulation` (a bath: a
                % manipulation valued by its formulation, Jess Haley,
                % 2026-10-21) takes its value through `value_id`; its own
                % `value` is then empty and the shared formulation document,
                % checked when it is built, holds the ingredients
                % (did-schema statement.json, `value_id`). Ported from
                % claude/port-88 ff6d542.
                if hasEdge(doc, 'value_id')
                    continue;
                end
                v = fieldOf(doc, 'value');
                hasIngredients = isstruct(v) && isfield(v, 'ingredients') && ~isAbsent(v.ingredients);
                if ~hasIngredients && ~any(strcmp(edgeNames, 'product_id'))
                    violated(ruleName, className, ...
                        'give `value.ingredients`, a `product_id` edge, or both.');
                end
            case 'ingredients_match_edges'
                % did-schema dose.json (Jess Haley, 2026-10-21 [dose per
                % ingredient]): `value.ingredients` has exactly one entry per
                % `ingredient_id` edge, in the same order. Checkable here.
                v = fieldOf(doc, 'value');
                nIng = 0;
                if isstruct(v) && isfield(v, 'ingredients') && ~isAbsent(v.ingredients)
                    nIng = numel(v.ingredients);
                end
                nEdge = sum(strcmp(edgeNames, 'ingredient_id') ...
                    | ~cellfun(@isempty, regexp(edgeNames, '^ingredient_id_\d+$', 'once')));
                if nIng ~= nEdge
                    violated(ruleName, className, sprintf( ...
                        ['`value.ingredients` has %d entr(ies) and the dose has %d ' ...
                         '`ingredient_id` edge(s); they must match one to one.'], nIng, nEdge));
                end
            case 'ingredient_in_formulation'
                % NOT checkable on the dose alone: it needs the formulation
                % the dose's formulation_id names (did-schema dose.json: "a
                % batch (database) check, or a builder check when the
                % formulation is at hand"). did2.build builds one document and
                % never has the formulation at hand, so this rule is KNOWN and
                % deliberately left to a batch check -- listed here so it is
                % not an unknown rule, and so the gap is in one place. A
                % caller that holds both documents (a migrator, an import)
                % runs did2.build.checkDoseIngredients(dose, formulation).
                continue;
            case 'method_shared_and_own'
                % did-schema interaction.json (Jess Haley 2026-10-22 [method
                % shared plus own], [rules and clock_alignment tenet]; it
                % replaces "never both", team 2026-08-09): a statement with
                % `method_id` may ALSO carry an inline `method` whose
                % `parameters` add settings only this run had -- its `term`
                % empty, and no parameter variable one of the shared method
                % document's. The term half is checked here. The variable half
                % needs the shared method document, which did2.build never has
                % at hand; a caller holding both runs
                % did2.build.checkMethodSharedAndOwn(statement, method).
                if (hasEdge(doc, 'method_id') || hasEdge(doc, 'method_parameters_id')) ...
                        && isfield(doc, 'method') && isstruct(doc.method) && isscalar(doc.method) ...
                        && isfield(doc.method, 'term') && ~isBlankValue(doc.method.term)
                    violated(ruleName, className, sprintf( ...
                        ['a `method_id` names the shared method, so the inline ' ...
                         '`method` only adds settings: its `term` must be empty ' ...
                         '(got "%s").'], termKey(doc.method.term)));
                end
            case 'assertion_no_time_dimension'
                % did-schema assertion.json (Jess Haley 2026-10-22 [rules and
                % clock_alignment tenet]; T2 [T2 time-varying property]): an
                % assertion is a timeless fact, so no dimension of its value is
                % time and no covariate is a time along one. Checked on the
                % document's own `dimensions` / `covariates`; a body that points
                % up at an assertion is a separate document (a batch check).
                % A time is recognised BY NODE (om:Time time, EMPTY:0000368
                % onset time, EMPTY:0000369 offset time, EMPTY:0000140
                % encounter onset time) or, for a term with no node, by those
                % labels -- writers name the time axis {name: 'time'}.
                tDims = a6Field(doc, a6, 'dimensions');
                if isstruct(tDims) && isfield(tDims, 'term')
                    for k = 1:numel(tDims)
                        if isTimeTerm(tDims(k).term)
                            violated(ruleName, sprintf('%s dimension %d', className, k - 1), ...
                                ['an assertion has no time dimension; what varies in ' ...
                                 'time is stated by an interaction (T2).']);
                        end
                    end
                end
                tCovs = a6Field(doc, a6, 'covariates');
                if isstruct(tCovs) && isfield(tCovs, 'variable')
                    for k = 1:numel(tCovs)
                        if isTimeTerm(tCovs(k).variable)
                            violated(ruleName, sprintf('%s covariate %d', className, k - 1), sprintf( ...
                                ['an assertion has no time along a dimension (covariate ' ...
                                 '"%s"); what varies in time is stated by an interaction (T2).'], ...
                                termKey(tCovs(k).variable)));
                        end
                    end
                end
            case 'datum_order_multidimensional'
                % did-schema sampled_body.json (Jess Haley 2026-10-22
                % [covariate rules named] 6.3a; named by [audit mechanical
                % fixes 2]). Checked in part 2 under this name, both halves:
                % required with more than one dimension, empty with one or
                % none.
                continue;
            case 'fit_metric_unit'
                fitMetricUnit(doc, a6, ruleName, className);
            case 'fixed_unit'
                % [fixed units are machine-readable] (Jess Haley,
                % 2026-12-27; VH-Lab/DID-matlab#744): see the header. The
                % fields of every class in the chain are read, once, in the
                % document as written (its fields under their declared
                % names)
                if ~fixedUnitChecked
                    fixedUnit(cache, chain, written, a6, ruleName, className);
                    fixedUnitChecked = true;
                end
            case 'one_canonical_slot'
                % [one shape for measured numbers]: see the header
                oneCanonicalSlot(cache, fieldOf(doc, 'value'), ruleName, className);
            case 'osmolarity_osmolar_slot'
                % did-schema formulation.json `osmolarity`: see the header
                osmolaritySlot(cache, fieldOf(doc, 'value'), ruleName, className);
            case 'fit_symbols_named'
                % [a fit with an equation names every symbol] (Decided by
                % Jess Haley, 2026-12-03; the rule name is Proposed (not
                % decided)): see did2.build.checkFitSymbolsNamed
                fitSymbolsNamed(doc, className);
            case {'absolute_reading_no_origin', 'reading_one_epoch_frame', ...
                    'reading_end_not_before_start', 'origin_acyclic', ...
                    'time_shared_or_inline', 'assertion_no_time', ...
                    'interaction_has_time', 'origin_relation_with_frame_or_origin', ...
                    'clock_owner_with_inline_time', 'time_names_frame_unless_date'}
                % Jess Haley 2026-11-30 [time combinations refused by rule]:
                % the per-document halves (see the header and timeRule)
                timeRule(doc, ruleName, className, chain);
            case 'one_kind_cell'
                % [a quantity cell is named for its kind] (Jess Haley,
                % 2026-12-02): see the header
                oneKindCell(cache, className, written, ruleName);
            case 'receptive_field_planes'
                % [receptive field result declared] (Decided by Jess Haley,
                % 2026-12-16, did-schema did_v2_go_forward_class_audit.md;
                % did-schema#591; the rule NAME is the builder's): the
                % statement half, its variable one of the two planes and its
                % value in bodies. The bodies' axes need the bodies: a caller
                % holding them runs did2.build.checkReceptiveFieldPlanes(
                % statement, bodies) (hartley_calc does)
                did2.build.checkReceptiveFieldPlanes(written);
            case 'relative_reading_owner'
                % [time combinations refused by rule], [time readings have no
                % clock term]: whether the origin is an epoch or a device is a
                % fact of the ORIGIN document, which did2.build never has at
                % hand. KNOWN, and left to the caller that holds it (a
                % migrator, an import): did2.build.checkTimeOrigins(time, docs).
                continue;
            case 'byte_order_multibyte'
                % Decided by Jess Haley, 2026-12-27 [one consistency batch]
                % (did-schema did_v2_go_forward_class_audit.md; the 2026-12-27
                % v2 schema review's D10; VH-Lab/DID-matlab#750): a
                % sampled_body of a multi-byte `data_type` states its
                % `byte_order`. The type is the OWNER's `data_type` (a
                % sampled_body never repeats it, did-schema value.json), which
                % did2.build never has at hand while building the body.
                % KNOWN, and left to the caller holding the owner and its
                % bodies: did2.build.checkByteOrderMultibyte(owner, bodies).
                % It lands here before did-schema declares it on
                % sampled_body (siblings first).
                continue;
            otherwise
                error('did2:build:unknownRule', ...
                    ['Class "%s" declares rule "%s", which did2.build does ' ...
                     'not know how to check. Add it to +build/private/' ...
                     'checkRules.m rather than building unchecked documents.'], ...
                    chain{c}, ruleName);
        end
    end
end

% ---- 2. builder checks ----------------------------------------------------
% AMENDMENT 6's pair is read only on a document whose chain holds `data` (and
% every value class under it) or `acquisition_epoch` (a6, above).
% coordinate_system has its own, unrelated list of axes ({axis,
% positive_direction, spacing}; `axes` since Jess Haley 2026-10-22
% [coordinate system names], `dimensions` before).
dims = a6Field(doc, a6, 'dimensions');
covs = a6Field(doc, a6, 'covariates');
conditions = fieldOf(doc, 'conditions');
[seen, covIdent] = checkDimensionsCovariates(dims, covs, any(strcmp(chain, 'sampled_body')), className);
% [covariate details] 5.3a (Jess Haley 2026-10-22): an acquisition_epoch's
% dimensions carry no `chunk`.
if any(strcmp(chain, 'acquisition_epoch')) && isfield(doc, 'dimensions')
    eDims = doc.dimensions;
    if iscell(eDims); eDims = [eDims{:}]; end
    if isstruct(eDims) && isfield(eDims, 'chunk')
        for k = 1:numel(eDims)
            if ~isAbsent(eDims(k).chunk)
                violated('dimension_chunk_sampled_only', ...
                    sprintf('%s acquisition_epoch dimension %d', className, k - 1), ...
                    'an acquisition_epoch''s dimensions carry no `chunk`; `chunk` is a sampled_body''s.');
            end
        end
    end
end
condSeen = {};
if isstruct(conditions)
    for k = 1:numel(conditions)
        given = valueForms(conditions(k));
        if numel(given) ~= 1
            violated('conditions_one_value', className, sprintf( ...
                'condition %d carries %d value forms (%s); exactly one of term, quantity or numeric, count, text, matrix, logical.', ...
                k, numel(given), strjoin(given, ', ')));
        end
        newShapeFields(conditions(k), given{1}, 'conditions_one_value', ...
            sprintf('%s condition %d', className, k));
        n = valueCount(conditions(k), given{1});
        if n == 0 && strcmp(given{1}, 'quantity') ...
                && canonicalListedAsGap(written, conditions(k).quantity, k)
            % [missing facts are needs info] (Jess Haley, 2026-10-29),
            % [canonical absent only as needs info] (2026-10-30) and [gap
            % accepted when the report lists it] (2026-11-01), did-schema
            % did_v2_go_forward_class_audit.md: a quantity's canonical may be
            % absent only when the run's migration report lists it. Its one
            % value is then the source_value it keeps (first use: an image
            % stack's acquisition time on a clock that is not UTC,
            % [acquisition time on its clock])
            n = 1;
        end
        if n == 0 && strcmp(given{1}, 'numeric') ...
                && numericListedAsGap(written, conditions(k), k)
            % the same in the new numeric shape: `numeric` absent, the
            % source_numeric kept, the gap <block>.conditions(K).numeric
            n = 1;
        end
        if n ~= 1
            violated('conditions_one_value', className, sprintf( ...
                'condition %d carries %d values; a condition is ONE value true of the whole statement (use a covariate along a dimension for more).', k, n));
        end
        condSeen{end+1} = termKey(conditions(k).variable); %#ok<AGROW>
    end
end
% variable_once, relaxed for covariates (Jess Haley, 2026-11-01, "Yes, relax
% it", did-schema did_v2_data_body_model_plan.md [covariate variable may
% repeat]): a covariate is identified by its variable, its `along` and the
% `key_id` entry it indexes, so two covariates may share a variable when they
% differ in either (a channel x channel matrix; the two gene columns of a
% gene-list mapping). A condition has no axis and no list, so its variable
% appears once across the conditions and every covariate.
dup = [duplicates(covIdent), duplicates(condSeen), ...
    reshape(intersect(condSeen(~cellfun(@isempty, condSeen)), ...
                      seen(~cellfun(@isempty, seen))), 1, [])];
if ~isempty(dup)
    violated('variable_once', className, sprintf( ...
        ['variable(s) %s appear more than once across covariates and conditions ' ...
         '(two covariates may share a variable only when they differ in `along` or `key`; ' ...
         'a condition''s variable appears once).'], strjoin(unique(dup), ', ')));
end

hasMethodEdge = any(ismember(edgeNames, {'method_id', 'method_parameters_id'}));
% "never both" (team 2026-08-09) holds until the schema declares
% method_shared_and_own (Jess Haley 2026-10-22 [method shared plus own]),
% which replaces it: then an inline block beside `method_id` is allowed and
% part 1 checks its term is empty.
sharedPlusOwn = chainDeclaresRule(cache, chain, 'method_shared_and_own');
[params, inline] = parametersOf(chain, doc);
if inline && hasMethodEdge && ~sharedPlusOwn
    violated('parameters_not_both', className, ...
        ['an inline `method` (its term or parameters) and a `method_id` edge ' ...
         'were both given (`method_parameters` / `method_parameters_id` before ' ...
         'did-schema #88).']);
end
if ~isAbsent(params) && isstruct(params)
    pseen = cell(1, numel(params));
    for k = 1:numel(params)
        given = valueForms(params(k));
        if numel(given) ~= 1
            violated('parameter_one_form', className, sprintf( ...
                'parameter %d carries %d value forms (%s); exactly one of term, quantity or numeric, count, text, matrix, logical.', ...
                k, numel(given), strjoin(given, ', ')));
        end
        newShapeFields(params(k), given{1}, 'parameter_one_form', ...
            sprintf('%s parameter %d', className, k));
        if valueCount(params(k), given{1}) ~= 1
            violated('parameter_one_form', className, sprintf( ...
                'parameter %d carries %d values; a parameter is ONE value.', ...
                k, valueCount(params(k), given{1})));
        end
        pseen{k} = termKey(params(k).variable);
    end
    dup = duplicates(pseen);
    if ~isempty(dup)
        violated('parameter_variable_once', className, sprintf( ...
            'parameter variable(s) %s appear more than once.', strjoin(dup, ', ')));
    end
end

% datum_order_multidimensional (did-schema sampled_body.json; Jess Haley
% 2026-10-22 [covariate rules named] 6.3a): a sampled body of more than one
% dimension states `datum_order`; with one dimension or none it is left empty.
% The builder checked the first half as `datum_order_multidimension` before
% the schema named the rule; the empty half is checked once the schema
% declares the rule.
if any(strcmp(chain, 'sampled_body'))
    nBodyDims = 0;
    if isstruct(dims); nBodyDims = numel(dims); end
    datumOrder = fieldOf(doc, 'datum_order');
    if nBodyDims > 1 && isAbsent(datumOrder)
        violated('datum_order_multidimensional', className, sprintf( ...
            'the body has %d dimensions, so `datum_order` (''C'' or ''F'') must be given.', nBodyDims));
    end
    if nBodyDims <= 1 && ~isAbsent(datumOrder) ...
            && chainDeclaresRule(cache, chain, 'datum_order_multidimensional')
        violated('datum_order_multidimensional', className, sprintf( ...
            ['the body has %d dimension(s), so `datum_order` is meaningless and ' ...
             'left empty (got ''%s'').'], nBodyDims, char(datumOrder)));
    end
end

for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'require_inherited') || isempty(s.require_inherited)
        continue;
    end
    required = cellstr(s.require_inherited);
    for r = 1:numel(required)
        name = required{r};
        if any(strcmp(edgeNames, name))
            continue;
        end
        v = fieldOf(doc, name);
        if isAbsent(v)
            violated('require_inherited', className, sprintf( ...
                'class "%s" requires the inherited `%s`, which was not given.', chain{c}, name));
        end
    end
end

valueInClosedSet(cache, doc, className);
conditionBindings(cache, conditions, className, chain, doc);
end

function conditionBindings(cache, conditions, className, chain, doc)
% condition_binding (did-schema#628; the check NAME is the builder's): each
% condition whose variable has a did-schema `condition_bindings` row for a
% class in CHAIN carries that row's value form, takes its term from the
% row's closed list when it lists `values`, and stands beside the condition
% the row's `requires_condition` names (did2.schema.conditionBindingProblems;
% Decided by Jess Haley, 2026-12-22 [the pyramid reduction terms],
% [anti-aliased decimation is a reduction]). A row's closed list may govern
% only a document whose field has a value (`values_when`: a reduced level,
% `redundant` true), and a `required` row's condition must be given beside
% its requires_condition (did-schema#643; Decided by Jess Haley, 2026-12-26
% [the statistics a pyramid level names], [a decimated level names its
% filter]); a `required` row may hold only on a document whose field is a
% given term (`required_when` {field, node}, e.g. a rig's epoch file format
% assertion, `variable` EMPTY:0000548, gives its epoch file role;
% did-schema#653), so a document with no conditions is checked too. DOC is
% the flat document, for `values_when` and `required_when`. The value form and
% requires_condition are armed with strictMode('BindingConformance'); the
% closed list with strictMode('TermRegistry'), as value_in_set, so a
% migration that disarms the term registry disarms it too.
if isAbsent(conditions)
    conditions = [];   % a required_when row may still require one
end
checkForm = did2.schema.cache.strictMode('BindingConformance');
checkList = did2.schema.cache.strictMode('TermRegistry');
if ~checkForm && ~checkList
    return;
end
[formProblems, listProblems] = did2.schema.conditionBindingProblems( ...
    conditions, chain, cache.bindingRegistry, doc);
if checkForm && ~isempty(formProblems)
    violated('condition_binding', className, [strjoin(formProblems, '; ') ...
        '. A condition binding is changed in DID-schema''s binding_registry_meta.json ' ...
        '(`condition_bindings`), through review.']);
end
if checkList && ~isempty(listProblems)
    error('did2:build:valueOutsideSet', ...
        ['value_in_set (%s): %s. A closed value list is changed in DID-schema''s ' ...
         'binding_registry_meta.json, through review.'], className, strjoin(listProblems, '; '));
end
end

function valueInClosedSet(cache, doc, className)
% value_in_set: a statement whose variable's binding row lists `values` (a
% CLOSED list; DID-schema binding_registry_meta.json, Jess Haley
% 2026-10-21) takes its term value from that list. Armed with the term
% registry check (strictMode 'TermRegistry'); a migration disarms both.
variable = fieldOf(doc, 'variable');
if ~isstruct(variable) || ~did2.schema.cache.strictMode('TermRegistry')
    return;
end
value = [];
if isfield(doc, 'value') && isstruct(doc.value) && isfield(doc.value, 'node')
    value = doc.value;
end
if isempty(value)
    return;
end
[tf, reason] = did2.schema.valueInSet(variable, value, cache.bindingRegistry);
if ~tf
    error('did2:build:valueOutsideSet', ...
        ['value_in_set (%s): %s. A closed value list is changed in DID-schema''s ' ...
         'binding_registry_meta.json, through review.'], className, reason);
end
end

% -------------------------------------------------------------------------

function endConsistent(v, ruleName, className)
% `value.end` needs `value.start`, is not before it, and agrees with
% `value.duration` when both are given (end = start + duration, to 1 ms).
% Works for both time-reference forms: an offset cell {seconds} or a
% wall-clock cell {utc}.
if ~isstruct(v) || ~isfield(v, 'end') || isAbsent(v.end)
    return;
end
if ~isfield(v, 'start') || isAbsent(v.start)
    violated(ruleName, className, '`value.end` is given without `value.start`.');
end
t0 = timeOf(v.start);
t1 = timeOf(v.end);
if isnan(t0) || isnan(t1)
    return;   % a source value with no canonical time: nothing to compare
end
if t1 < t0
    violated(ruleName, className, sprintf( ...
        '`value.end` is %.3f s before `value.start`.', t0 - t1));
end
if isfield(v, 'duration') && ~isAbsent(v.duration) && isfield(v.duration, 'seconds') ...
        && ~isAbsent(v.duration.seconds)
    d = double(v.duration.seconds);
    if abs((t1 - t0) - d) > 1e-3
        violated(ruleName, className, sprintf( ...
            ['`value.duration` (%.3f s) and `value.end` - `value.start` (%.3f s) ' ...
             'disagree; when both are given, end = start + duration.'], d, t1 - t0));
    end
end
end

function t = timeOf(cell)
% seconds: an offset cell's `seconds`, or a wall-clock cell's `utc` as
% seconds since 1970 (NaN when neither can be read)
t = NaN;
if ~isstruct(cell)
    return;
end
if isfield(cell, 'seconds') && ~isAbsent(cell.seconds)
    t = double(cell.seconds);
elseif isfield(cell, 'utc') && ~isAbsent(cell.utc)
    u = char(cell.utc);
    for fmt = {'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''', 'yyyy-MM-dd''T''HH:mm:ss''Z''', ...
            'yyyy-MM-dd''T''HH:mm''Z'''}
        try
            d = datetime(u, 'InputFormat', fmt{1}, 'TimeZone', 'UTC');
            t = posixtime(d);
            return;
        catch
        end
    end
end
end

function v = fieldOf(doc, name)
% the flat document's field NAME, [] when it has none
v = [];
if isfield(doc, name)
    v = doc.(name);
end
end

function v = a6Field(doc, a6, name)
% AMENDMENT 6's `dimensions` / `covariates`: read only when the chain holds
% `data` or `acquisition_epoch` (A6)
v = [];
if a6
    v = fieldOf(doc, name);
end
end

function [seen, ident] = checkDimensionsCovariates(dims, covs, isSampledBody, className)
%CHECKDIMENSIONSCOVARIATES did-schema data_body AMENDMENT 6 (Jess Haley,
%   2026-10-22 [covariates], [along by index], [matrix covariate]): the rules
%   on a value's `dimensions` and `covariates`. Returns the covariates'
%   variable identities (SEEN) and their full identities, variable + `along`
%   + `key` (IDENT, labelled by the variable), for variable_once.
seen = {};
ident = {};
nDims = 0;
extents = [];
if isstruct(dims)
    nDims = numel(dims);
    extents = zeros(1, nDims);
    for k = 1:nDims
        extents(k) = double(dims(k).n);
        if ~isSampledBody && isfield(dims, 'chunk') && ~isAbsent(dims(k).chunk)
            violated('dimension_chunk_sampled_only', sprintf('%s dimension %d', className, k - 1), ...
                '`chunk` is set only on the dimensions of a sampled_body.');
        end
    end
end
if ~isstruct(covs)
    return;
end
for k = 1:numel(covs)
    c = covs(k);
    where = sprintf('%s covariate %d', className, k - 1);
    along = [];
    if isfield(c, 'along'); along = c.along; end
    if iscell(along); along = cell2mat(along); end
    along = double(reshape(along, 1, []));
    if isempty(along)
        violated('covariate_along', where, ...
            'a covariate runs along at least one dimension; a fact true of the whole value is a condition.');
    end
    if numel(unique(along)) ~= numel(along)
        violated('covariate_along', where, sprintf('`along` repeats a dimension: %s.', mat2str(along)));
    end
    if any(along < 0 | along ~= round(along) | along >= nDims)
        violated('covariate_along', where, sprintf( ...
            '`along` %s names a dimension the value does not have (it has %d; indices are 0-based).', ...
            mat2str(along), nDims));
    end
    hasOrigin = isfield(c, 'origin') && ~isAbsent(c.origin);
    hasSpacing = isfield(c, 'spacing') && ~isAbsent(c.spacing);
    if hasOrigin ~= hasSpacing
        violated('covariate_one_value_form', where, '`origin` and `spacing` are given together or not at all.');
    end
    given = {};
    if hasOrigin && hasSpacing; given{end+1} = 'origin+spacing'; end
    % `key` (Jess Haley, 2026-11-01, "Yes, rename document to key", did-schema
    % did_v2_data_body_model_plan.md [covariate key]); the old `document`
    % spelling is not read (an undeclared field).
    % `numeric`: the new shape's number ([one shape for measured numbers],
    % Jess Haley, 2026-11-17, did-schema did_v2_numeric_shape_plan.md; read
    % beside the old forms until step 4 of its section 9)
    for f = {'quantity', 'numeric', 'count', 'term', 'text', 'logical', 'matrix', 'key'}
        if isfield(c, f{1}) && ~isAbsent(c.(f{1})) ...
                && ~(strcmp(f{1}, 'key') && isequal(c.(f{1}), -1))   % -1: the blank, not used
            given{end+1} = f{1}; %#ok<AGROW>
        end
    end
    if numel(given) ~= 1
        violated('covariate_one_value_form', where, sprintf( ...
            'carries %d value forms (%s); exactly one of origin+spacing, quantity or numeric, count, term, text, logical, matrix, key.', ...
            numel(given), strjoin(given, ', ')));
    end
    form = given{1};
    newShapeFields(c, form, 'covariate_one_value_form', where);
    hasIndex = isfield(c, 'index') && ~isAbsent(c.index);
    if hasIndex && ~strcmp(form, 'key')
        % [key covariate index]: `index` picks entries of a keyed document
        violated('covariate_one_value_form', where, sprintf( ...
            '`index` goes only with `key`; this covariate is given by %s.', form));
    end
    if any(strcmp(form, {'origin+spacing', 'key'})) && numel(along) ~= 1
        violated('covariate_single_dimension_forms', where, sprintf( ...
            'a covariate given by %s runs along exactly one dimension; `along` has %d.', form, numel(along)));
    end
    if isfield(c, 'cyclic') && isTrue(c.cyclic) ...
            && ~(any(strcmp(form, {'origin+spacing', 'quantity', 'numeric'})) && numel(along) == 1)
        % Jess Haley 2026-10-22 [covariate details], 5.1a
        violated('covariate_cyclic', where, sprintf( ...
            ['`cyclic` applies only to an origin+spacing or a quantity covariate ' ...
             'along exactly one dimension (this one is %s along %d).'], form, numel(along)));
    end
    covariateShape(c, form, extents(along + 1), where);
    seen{end+1} = termKey(c.variable); %#ok<AGROW>
    keyIndex = -1;
    if strcmp(form, 'key')
        keyIndex = double(covariateKeyOf(c));
    end
    if ~isempty(seen{end})
        ident{end+1} = sprintf('%s (along %s, key %d)', seen{end}, mat2str(sort(along)), keyIndex); %#ok<AGROW>
    end
end
end

function k = covariateKeyOf(c)
% The `key_id` entry a covariate indexes ([covariate key]); -1 when unset.
k = -1;
if isfield(c, 'key') && ~isAbsent(c.key) && ~isequal(c.key, -1)
    k = c.key;
end
end

function covariateShape(c, form, ext, where)
% Shape: the extents of the `along` dimensions, in that order; for `matrix`,
% those extents followed by the array's own shape (AMENDMENT 6).
switch form
    case 'origin+spacing'
        return;   % generated
    case 'key'
        % n entries of another document (a batch check); with `index`
        % ([key covariate index], Jess Haley 2026-11-01), one 0-based entry
        % number per position instead, each below that document's length
        % (also a batch check)
        if isfield(c, 'index') && ~isAbsent(c.index)
            ix = c.index;
            if iscell(ix); ix = cell2mat(ix); end
            if ~(isnumeric(ix) && isreal(ix) && all(isfinite(ix(:))) ...
                    && all(ix(:) >= 0) && all(ix(:) == round(ix(:))))
                violated('covariate_shape', where, ...
                    '`index` holds 0-based entry numbers: integers >= 0.');
            end
            shapeMatches(ix, ext, false, 'index', where);
        end
        return;
    case 'quantity'
        for f = {'value', 'source_value'}
            if isfield(c.quantity, f{1}) && ~isAbsent(c.quantity.(f{1}))
                shapeMatches(c.quantity.(f{1}), ext, false, sprintf('quantity.%s', f{1}), where);
            end
        end
    case 'matrix'
        shapeMatches(c.matrix, ext, true, 'matrix', where);
    case 'numeric'
        % the new shape's number: one per position (as `quantity`), or an
        % array at each position (as `matrix`: "an array at each position
        % adds dimensions", did_v2_numeric_shape_plan.md section 4)
        for f = {'numeric', 'source_numeric'}
            if isfield(c, f{1}) && ~isAbsent(c.(f{1})) && isnumeric(c.(f{1}))
                v = c.(f{1});
                shapeMatches(v, ext, numel(v) ~= prod(ext), f{1}, where);
            end
        end
    otherwise
        shapeMatches(c.(form), ext, false, form, where);
end
end

function newShapeFields(entry, form, ruleName, where)
%NEWSHAPEFIELDS The fields of the new numeric shape go with their form
%   ([one shape for measured numbers], Jess Haley, 2026-11-17, did-schema
%   did_v2_numeric_shape_plan.md section 6, "New"): source_numeric and
%   tolerance only with numeric; unit and source_unit with numeric or
%   origin; spacing, source_origin and source_spacing only with origin, and
%   origin and spacing flat numbers. Checked on an entry that carries a field
%   only the new shape has; an entry in the old shape is checked as before
%   (step 1 of the plan's section 9 reads both). FORM is the entry's one form
%   ('origin+spacing' for a regular covariate). "numeric has a unit, unless
%   the variable is unitless or the run's report lists a gap" waits for the
%   classes to declare which variables are unitless (step 3) and is not
%   checked here.
if ~isNewShapeEntry(entry)
    return;
end
isNumeric = strcmp(form, 'numeric');
isOrigin = strcmp(form, 'origin+spacing');
only = {'source_numeric', isNumeric, 'numeric'; ...
        'tolerance', isNumeric, 'numeric'; ...
        'unit', isNumeric || isOrigin, 'numeric or origin'; ...
        'source_unit', isNumeric || isOrigin, 'numeric or origin'; ...
        'source_origin', isOrigin, 'origin'; ...
        'source_spacing', isOrigin, 'origin'};
for r = 1:size(only, 1)
    name = only{r, 1};
    if isfield(entry, name) && ~isAbsent(entry.(name)) && ~only{r, 2}
        violated(ruleName, where, sprintf( ...
            '`%s` goes only with %s in the new numeric shape; this entry is given by %s.', ...
            name, only{r, 3}, form));
    end
end
for n = {'origin', 'spacing'}
    if isfield(entry, n{1}) && ~isAbsent(entry.(n{1})) && isstruct(entry.(n{1}))
        violated(ruleName, where, sprintf( ...
            ['`%s` is a flat number in the new numeric shape (with source_origin, ' ...
             'source_spacing); this entry mixes it with the old {value, source_value} block.'], n{1}));
    end
end
end

function tf = isNewShapeEntry(entry)
% An entry carrying a field only the new numeric shape has.
tf = false;
for f = {'numeric', 'source_numeric', 'tolerance', 'source_origin', 'source_spacing'}
    if isfield(entry, f{1}) && ~isAbsent(entry.(f{1}))
        tf = true;
        return;
    end
end
for f = {'origin', 'spacing'}
    if isfield(entry, f{1}) && ~isAbsent(entry.(f{1})) && isnumeric(entry.(f{1}))
        tf = true;
        return;
    end
end
end

function shapeMatches(v, ext, isMatrix, what, where)
if isMatrix
    sz = size(v);
    sz(end+1:numel(ext)) = 1;
    if numel(ext) == 1 && ext == 1 && sz(1) ~= 1
        % one position: JSON may drop the leading length-1 axis of the array
        return;
    end
    if ~isequal(sz(1:numel(ext)), ext)
        violated('covariate_shape', where, sprintf( ...
            '`%s` has leading shape %s, but the `along` dimensions'' extents are %s.', ...
            what, mat2str(sz(1:numel(ext))), mat2str(ext)));
    end
    return;
end
if numel(v) ~= prod(ext)
    violated('covariate_shape', where, sprintf( ...
        '`%s` has %d value(s), but the `along` dimensions'' extents are %s (%d positions).', ...
        what, numel(v), mat2str(ext), prod(ext)));
end
if numel(ext) > 1 && ~isvector(v)
    % along several dimensions the array keeps their shape (a flat list of
    % the right count -- a struct array the builder flattened -- is accepted)
    sz = size(v);
    sz(end+1:numel(ext)) = 1;
    if ~isequal(sz(1:numel(ext)), ext)
        violated('covariate_shape', where, sprintf( ...
            '`%s` has shape %s, but the `along` dimensions'' extents are %s.', ...
            what, mat2str(size(v)), mat2str(ext)));
    end
end
end

function [params, inline] = parametersOf(chain, block)
%PARAMETERSOF The flat document's method settings, and whether they sit inline.
%   On the did-schema #88 shape (DID-schema V_eta_method_plan.md) a
%   statement, relation or clock_alignment_configuration carries
%   `method: {term, parameters}` inline and the standalone `method` document
%   carries `parameters` in its own block; before #88 the list was
%   `method_parameters`, inline on an interaction and on the standalone
%   `method_parameters` document. INLINE is true when the block carries an
%   inline method (on #88 its term alone counts: the block OR the edge, never
%   both) -- the standalone document's own list is not inline. Which
%   document is the standalone one is read from its class CHAIN.
params = [];
inline = false;
if isfield(block, 'method') && isstruct(block.method) && isscalar(block.method) ...
        && (isfield(block.method, 'term') || isfield(block.method, 'parameters'))
    inline = true;
    if isfield(block.method, 'parameters')
        params = block.method.parameters;
    end
elseif any(strcmp(chain, 'method')) && isfield(block, 'parameters')
    params = block.parameters;
elseif isfield(block, 'method_parameters') && ~isAbsent(block.method_parameters)
    params = block.method_parameters;
    inline = ~any(strcmp(chain, 'method_parameters'));
end
end

function given = valueForms(entry)
%VALUEFORMS The value forms a condition or parameter entry carries.
arguments
    entry (1,1) struct
end

given = {};
% `logical` since Jess Haley 2026-10-22 [logical entries] (F2a)
for f = {'term', 'quantity', 'numeric', 'count', 'text', 'matrix', 'logical'}
    if isfield(entry, f{1}) && ~isAbsent(entry.(f{1}))
        given{end+1} = f{1}; %#ok<AGROW>
    end
end
% the new shape ([one shape for measured numbers]): a number kept only as the
% source wrote it is the `numeric` form, its canonical absent (as a quantity
% with only a source_value is the `quantity` form)
if ~any(strcmp(given, 'numeric')) && isfield(entry, 'source_numeric') ...
        && ~isAbsent(entry.source_numeric)
    given{end+1} = 'numeric';
end
end

function tf = canonicalListedAsGap(doc, quantity, k)
%CANONICALLISTEDASGAP True when condition K's quantity keeps a source_value
%   and the run's migration report lists its canonical as a gap
%   (<block>.conditions(K).quantity.value).
tf = false;
if ~isstruct(quantity) || ~isscalar(quantity) || ~isfield(quantity, 'source_value') ...
        || isAbsent(quantity.source_value)
    return;
end
named = did2.schema.reportedGaps(doc);
suffix = sprintf('.conditions(%d).quantity.value', k);
tf = any(cellfun(@(f) endsWith(f, suffix) || strcmp(f, suffix(2:end)), named));
end

function tf = numericListedAsGap(doc, entry, k)
%NUMERICLISTEDASGAP canonicalListedAsGap in the new numeric shape: condition
%   K keeps a source_numeric and the run's migration report lists its
%   canonical (<block>.conditions(K).numeric).
tf = false;
if ~isfield(entry, 'source_numeric') || isAbsent(entry.source_numeric)
    return;
end
named = did2.schema.reportedGaps(doc);
suffix = sprintf('.conditions(%d).numeric', k);
tf = any(cellfun(@(f) endsWith(f, suffix) || strcmp(f, suffix(2:end)), named));
end

function n = valueCount(entry, form)
%VALUECOUNT How many values one value form of an entry holds.
arguments
    entry (1,1) struct
    form (1,:) char
end

v = [];
if isfield(entry, form); v = entry.(form); end
switch form
    case 'quantity'
        n = 0;
        if isstruct(v) && isfield(v, 'value'); n = numel(v.value); end
    case {'matrix', 'numeric'}
        % the whole array is ONE value (AMENDMENT 4); the new shape's `numeric`
        % replaces both `quantity` and `matrix`, so it is one value too
        n = double(~isAbsent(v));
    case 'logical'
        n = numel(v);
    case 'text'
        n = double(~isAbsent(v));
        if ischar(v) && size(v, 1) > 1; n = size(v, 1); end
        if isstring(v); n = numel(v); end
    otherwise   % term (a struct per value), count
        n = numel(v);
end
end

function s = termKey(term)
%TERMKEY A comparable identity for an ontology term: the node when there is
%   one, else the name (T8: matched by name while the node is staged).
s = '';
if isstruct(term) && isfield(term, 'node') && ~isempty(term.node)
    s = char(term.node);
elseif isstruct(term) && isfield(term, 'name')
    s = char(term.name);
end
end

function d = duplicates(c)
d = {};
c = c(~cellfun(@isempty, c));
if isempty(c)
    return;
end
[u, ~, idx] = unique(c);
counts = accumarray(idx(:), 1);
if ~isempty(counts)
    d = reshape(u(counts > 1), 1, []);
end
end

function tf = isTrue(v)
tf = ~isempty(v) && (islogical(v) || isnumeric(v)) && all(v(:));
end

function tf = isBlankValue(v)
% Nothing filled at any depth: absent, or a struct / cell whose every leaf is
% blank ({node: '', name: ''} is a blank term). false and 0 are values.
if iscell(v)
    tf = all(cellfun(@isBlankValue, v));
elseif isstruct(v)
    tf = true;
    names = fieldnames(v);
    for e = 1:numel(v)
        for n = 1:numel(names)
            if ~isBlankValue(v(e).(names{n}))
                tf = false;
                return;
            end
        end
    end
else
    tf = isAbsent(v);
end
end

function tf = hasEdge(doc, name)
tf = false;
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
for k = 1:numel(doc.depends_on)
    d = doc.depends_on(k);
    if iscell(doc.depends_on)
        d = doc.depends_on{k};
    end
    % did2.build writes an edge as {name, document_id}; a v1-shaped one
    % carries `value`
    if strcmp(char(d.name), name) && ((isfield(d, 'document_id') && ~isAbsent(d.document_id)) ...
            || (isfield(d, 'value') && ~isAbsent(d.value)))
        tf = true;
        return;
    end
end
end

function tf = chainDeclaresRule(cache, chain, ruleName)
tf = false;
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'rules') || isempty(s.rules)
        continue;
    end
    rules = asDefs(s.rules);
    for r = 1:numel(rules)
        if strcmp(char(rules{r}.name), ruleName)
            tf = true;
            return;
        end
    end
end
end

function tf = isTimeTerm(term)
% A time, by node; a term with no node, by its label (case-insensitive).
tf = false;
if ~isstruct(term) || ~isscalar(term)
    return;
end
node = '';
if isfield(term, 'node') && ~isAbsent(term.node); node = char(term.node); end
if ~isempty(node)
    tf = any(strcmp(node, {'om:Time', 'EMPTY:0000368', 'EMPTY:0000369', 'EMPTY:0000140'}));
    return;
end
if isfield(term, 'name') && ~isAbsent(term.name)
    tf = any(strcmpi(strtrim(char(term.name)), ...
        {'time', 'onset time', 'offset time', 'encounter onset time'}));
end
end

function fitMetricUnit(doc, a6, ruleName, className)
%FITMETRICUNIT did-schema rule `fit_metric_unit` (Jess Haley 2026-10-22
%   [calculator units]), declared by the named calculators that read a fit
%   along the tuned axis (contrast_tuning_calculation,
%   spatial_frequency_tuning_calculation and
%   temporal_frequency_tuning_calculation at did-schema main 2f0d1f3;
%   tuning_curve.json declared it before [one real class per calculator]): a
%   fit metric read along the tuned axis (preferred_value,
%   half_maximum_below, half_maximum_above, bandwidth) is in the `unit` of
%   the curve's covariate along the tuned dimension. The metrics carry no
%   unit of their own, so what one document can show is that the fit and
%   the curve agree on it: a fit stating any of those metrics whose
%   `independent_variables` entry names a covariate's variable (by node,
%   else label) must give that covariate's `unit` (both blank for a
%   unitless variable). A metric whose declaration states its fixed unit
%   (`fixed_unit`) is checked against it by rule fixed_unit (fixedUnit
%   below).
metricNames = {'preferred_value', 'half_maximum_below', 'half_maximum_above', 'bandwidth'};
covs = a6Field(doc, a6, 'covariates');
if ~isstruct(covs) || ~isfield(covs, 'variable')
    return;
end
% the fit lists: a tuning value's (`value.model_fit`), or, [one real class per
% calculator] (Decided by Jess Haley, 2026-12-11), a named calculator's own
% result field holding `model_fit`, at the flat document's top level
lists = {};
fns = fieldnames(doc);
for j = 1:numel(fns)
    r = doc.(fns{j});
    if isstruct(r) && isscalar(r) && isfield(r, 'model_fit')
        lists{end+1} = r.model_fit; %#ok<AGROW>
    end
end
for b = 1:numel(lists)
    fits = lists{b};
    if iscell(fits); fits = [fits{:}]; end
    if ~isstruct(fits)
        continue;
    end
    for f = 1:numel(fits)
        fit = fits(f);
        if ~isfield(fit, 'metrics') || ~isstruct(fit.metrics) || ~isscalar(fit.metrics)
            continue;
        end
        stated = false;
        for m = metricNames
            if isfield(fit.metrics, m{1}) && ~isAbsent(fit.metrics.(m{1}))
                stated = true;
            end
        end
        if ~stated || ~isfield(fit, 'independent_variables') || ~isstruct(fit.independent_variables)
            continue;
        end
        iv = fit.independent_variables;
        for k = 1:numel(iv)
            if ~isfield(iv, 'variable')
                continue;
            end
            key = termKey(iv(k).variable);
            for c = 1:numel(covs)
                if isempty(key) || ~strcmp(termKey(covs(c).variable), key)
                    continue;
                end
                ivUnit = '';
                covUnit = '';
                if isfield(iv, 'unit'); ivUnit = termKey(iv(k).unit); end
                if isfield(covs, 'unit'); covUnit = termKey(covs(c).unit); end
                if ~strcmp(ivUnit, covUnit)
                    violated(ruleName, sprintf('%s model_fit %d', className, f - 1), sprintf( ...
                        ['the fit''s independent variable "%s" is in "%s", but the curve''s ' ...
                         'covariate along it is in "%s"; a fit metric is in the covariate''s unit.'], ...
                        key, ivUnit, covUnit));
                end
            end
        end
    end
end
end

function fixedUnit(cache, chain, written, a6, ruleName, className)
%FIXEDUNIT rule fixed_unit (see the header): every filled field of WRITTEN
%   whose declaration, in any class of CHAIN, carries `fixed_unit`, checked
%   against the units of the axis it is read along.
covs = a6Field(written, a6, 'covariates');
curveUnits = statedUnits(covs, 'the curve''s covariate');
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isfield(s, 'fields') || isempty(s.fields)
        continue;
    end
    fixedUnitWalk(asDefs(s.fields), written, '', curveUnits, ruleName, className);
end
end

function fixedUnitWalk(defs, holder, where, stated, ruleName, className)
% the declarations DEFS over the struct HOLDER (at WHERE); STATED the units
% of the axes a fixed-unit number here is read along (statedUnits)
for d = 1:numel(defs)
    def = defs{d};
    if ~isstruct(def) || ~isfield(def, 'name') || ~isfield(holder, char(def.name))
        continue;
    end
    name = char(def.name);
    v = holder.(name);
    at = name;
    if ~isempty(where)
        at = [where '.' name];
    end
    children = {};
    if isfield(def, 'fields') && ~isempty(def.fields)
        children = asDefs(def.fields);
    end
    if isfield(def, 'fixed_unit') && ~isAbsent(def.fixed_unit)
        unit = declaredFixedUnit(def.fixed_unit, at, ~isempty(children));
        if isFilledNumber(v)
            fixedUnitAgrees(unit, stated, at, ruleName, className);
        end
    end
    if isempty(children) || ~(isstruct(v) || iscell(v))
        continue;
    end
    if iscell(v)
        items = reshape(v, 1, []);
    else
        items = num2cell(reshape(v, 1, []));
    end
    for k = 1:numel(items)
        e = items{k};
        if ~isstruct(e) || ~isscalar(e)
            continue;
        end
        here = at;
        if numel(items) > 1
            here = sprintf('%s %d', at, k - 1);
        end
        inner = stated;
        if isfield(e, 'independent_variables')
            % a fit entry: its numbers are read along its own independent
            % variables
            inner = statedUnits(e.independent_variables, 'the fit''s independent variable');
        end
        fixedUnitWalk(children, e, here, inner, ruleName, className);
    end
end
end

function unit = declaredFixedUnit(u, at, hasChildren)
% the declaration's `fixed_unit` as a term {node, name}; a malformed one, or
% one on a field with fields of its own, is a schema error
if hasChildren
    error('did2:build:badSchema', ['%s declares `fixed_unit`, but it has fields of its ' ...
        'own; a fixed unit is on a number.'], at);
end
node = '';
name = '';
if isstruct(u) && isscalar(u)
    if isfield(u, 'node') && (ischar(u.node) || isstring(u.node)); node = strtrim(char(u.node)); end
    if isfield(u, 'name') && (ischar(u.name) || isstring(u.name)); name = strtrim(char(u.name)); end
end
if isempty(node) && isempty(name)
    error('did2:build:badSchema', ['%s declares `fixed_unit`, which is not a unit term ' ...
        '{node, name} with a node or a name.'], at);
end
unit = struct('node', node, 'name', name);
end

function tf = isFilledNumber(v)
% a number is given: a non-empty numeric with a value that is not NaN (an
% infinite bound is a real result)
tf = (isnumeric(v) || islogical(v)) && ~isempty(v) && ~all(isnan(double(v(:))));
end

function stated = statedUnits(list, what)
% the units LIST (covariates, or a fit's independent variables) states: a
% struct array {variable, unit, what}, blank units left out
stated = struct('variable', {}, 'unit', {}, 'what', {});
if iscell(list)
    items = reshape(list, 1, []);
elseif isstruct(list)
    items = num2cell(reshape(list, 1, []));
else
    return;
end
for k = 1:numel(items)
    e = items{k};
    if ~isstruct(e) || ~isscalar(e) || ~isfield(e, 'unit')
        continue;
    end
    u = unitTerm(e.unit);
    if isempty(u.node) && isempty(u.name)
        continue;
    end
    var = '';
    if isfield(e, 'variable'); var = termKey(e.variable); end
    stated(end+1) = struct('variable', var, 'unit', u, 'what', what); %#ok<AGROW>
end
end

function fixedUnitAgrees(unit, stated, at, ruleName, className)
% UNIT (a field's fixed unit) against each STATED axis unit of the same kind
[fixedNode, kind] = unitIdentity(unit);
if isempty(kind) || strcmp(kind, did2.schema.curieKey('om:one'))
    return;   % not convertible, or dimensionless: compared with nothing
end
for k = 1:numel(stated)
    other = stated(k).unit;
    [otherNode, otherKind] = unitIdentity(other);
    if ~strcmp(otherKind, kind)
        continue;   % another kind of quantity, or not convertible
    end
    if strcmp(otherNode, fixedNode)
        continue;   % the fixed unit itself
    end
    violated(ruleName, sprintf('%s %s', className, at), sprintf( ...
        ['the field''s fixed unit is "%s", but %s "%s" is in "%s", a unit of the same ' ...
         'kind; a number read along it would be in "%s", not in the fixed unit.'], ...
        unitText(unit), stated(k).what, stated(k).variable, unitText(other), unitText(other)));
end
end

function [node, kind] = unitIdentity(unit)
% the curieKey of the registered unit UNIT names (by node, else by name or
% synonym: did2.convert.toCanonical's lookup) and of the canonical unit it
% converts to; '' for each the term registry cannot give
node = '';
kind = '';
try
    [~, cu, c] = did2.convert.toCanonical([], unit, '', 'OnRefusal', 'empty');
catch
    return;
end
if isstruct(c.source_unit) && isfield(c.source_unit, 'node') && ~isempty(c.source_unit.node)
    node = did2.schema.curieKey(char(c.source_unit.node));
end
if ~isempty(c.factor) && isstruct(cu) && isfield(cu, 'node') && ~isempty(cu.node)
    kind = did2.schema.curieKey(char(cu.node));
end
end

function u = unitTerm(v)
% a unit as a term {node, name}: a term as given, a text as its name
u = struct('node', '', 'name', '');
if isstruct(v) && isscalar(v)
    if isfield(v, 'node') && (ischar(v.node) || isstring(v.node)); u.node = strtrim(char(v.node)); end
    if isfield(v, 'name') && (ischar(v.name) || isstring(v.name)); u.name = strtrim(char(v.name)); end
elseif ischar(v) || (isstring(v) && isscalar(v))
    u.name = strtrim(char(v));
end
end

function s = unitText(u)
% a unit as text, for a message
s = u.name;
if ~isempty(u.node)
    s = sprintf('%s (%s)', u.name, u.node);
end
end

function fitSymbolsNamed(doc, className)
% fit_symbols_named (see the header): the fits of the flat DOC's value cell.
% The value cell (renamed `value` by did2.build.document's ruleView) is itself
% one fit on a model_fit document, and holds the fit list `model_fit` on a
% tuning curve or a contrast sensitivity.
values = {};
if isfield(doc, 'value')
    values{end+1} = doc.value;
end
% [one real class per calculator] (Decided by Jess Haley, 2026-12-11,
% did-schema did_v2_go_forward_class_audit.md): a named tuning calculator's
% fits are in its own result field (orientation_direction_tuning, ...), a
% struct holding `model_fit` at the flat document's top level
fns = fieldnames(doc);
for j = 1:numel(fns)
    r = doc.(fns{j});
    if ~strcmp(fns{j}, 'value') && isstruct(r) && isscalar(r) && isfield(r, 'model_fit') ...
            && ~isfield(r, 'mean')
        did2.build.checkFitSymbolsNamed(r.model_fit, [className ' ' fns{j} '.model_fit']);
    end
end
for k = 1:numel(values)
    v = values{k};
    if ~isstruct(v) || ~isscalar(v)
        continue;
    end
    if isfield(v, 'model_fit')
        did2.build.checkFitSymbolsNamed(v.model_fit, [className ' model_fit']);
    elseif isfield(v, 'equation')
        did2.build.checkFitSymbolsNamed(v, className);
    end
end
end

function timeRule(doc, ruleName, className, chain)
%TIMERULE The per-document halves of the time-model rules (Decided by Jess
%   Haley, 2026-11-30 [time combinations refused by rule], did-schema
%   did_v2_go_forward_class_audit.md; #306). The time and its reading are
%   read by private/timeReading; the edges and the id are the flat DOC's own.
%   The halves that need another document are did2.build.checkTimeOrigins.
%   CHAIN is the document's class chain: a `time_reference` document is
%   itself a time (time_names_frame_unless_date).
t = timeReading(doc);
switch ruleName
    case 'absolute_reading_no_origin'
        % a date reading (an instant, or local wall-clock time on its frame's
        % clock: [a date reading is an ISO date-time, zone only when known])
        % counts from no other document
        origins = edgeIdsOf(doc, 'origin_id');
        if any(strcmp(t.kinds, 'absolute')) && ~isempty(origins)
            violated(ruleName, className, sprintf( ...
                ['the reading is a date (`datetime`), which counts from nothing, ' ...
                 'so the time names no `origin_id` (got %s).'], strjoin(origins, ', ')));
        end
    case 'reading_one_epoch_frame'
        % a frame of several epochs is a fact that holds across them (a
        % wiring), which has no one position to read; each epoch's reading
        % is on that epoch's own time
        frames = edgeIdsOf(doc, 'frame_id');
        if t.hasReading && numel(frames) > 1
            violated(ruleName, className, sprintf( ...
                ['the time''s frame lists %d documents (several epochs), so it carries ' ...
                 'no reading; a reading belongs on one epoch''s time.'], numel(frames)));
        end
    case 'reading_end_not_before_start'
        readingEndNotBeforeStart(t, ruleName, className);
    case 'origin_acyclic'
        % the one loop one document shows: an origin that is itself
        me = did2.document.idOf(doc);
        if ~isempty(me) && any(strcmp(edgeIdsOf(doc, 'origin_id'), me))
            violated(ruleName, className, sprintf( ...
                'the time''s `origin_id` names the document itself (%s); a time does not count from itself.', me));
        end
    case 'time_shared_or_inline'
        % [shared time for a moment in its own right]: "inline in the
        % interaction for a record's own moment, never both"; a directed
        % relation likewise has one time ([a directed relation has one
        % time], [a relation carries its own time], Jess Haley, 2026-12-27)
        if t.inline && hasEdge(doc, 'time_reference_id')
            violated(ruleName, className, sprintf( ...
                ['the %s names a shared time (`time_reference_id`) and carries ' ...
                 'an inline `time_reference`; give one.'], className));
        end
    case 'assertion_no_time'
        % #306 case 15: "every interaction has exactly one time, an
        % assertion none"
        given = {};
        if hasEdge(doc, 'time_reference_id'); given{end+1} = '`time_reference_id`'; end
        if t.inline; given{end+1} = 'an inline `time_reference`'; end
        if t.shared && t.hasReading; given{end+1} = 'a reading (`value.start` / `value.end`)'; end
        if ~isempty(given)
            violated(ruleName, className, sprintf( ...
                ['an assertion is a timeless fact and carries no time (got %s); ' ...
                 'what holds at a time is stated by an interaction (T2).'], strjoin(given, ', ')));
        end
    case 'interaction_has_time'
        % Decided by Jess Haley, 2026-12-02 [an interaction has a time]: "a
        % new rule `interaction_has_time` refuses an interaction with neither
        % a shared time nor an inline time (without one it belongs to no
        % session)". It stands in for the shared edge's `min_count` 1, which
        % the time model drops because a time may be inline instead. A
        % migrator that mints the time in a later pass still gives a
        % stand-in id when it builds (as it does for that `min_count`).
        if ~t.inline && ~hasEdge(doc, 'time_reference_id')
            violated(ruleName, className, ...
                ['the interaction has no time: give a shared time (`time_reference_id`) ' ...
                 'or an inline `time_reference`.']);
        end
        % Decided by Jess Haley, 2026-12-27 [every time names its frame]: "a
        % time with no frame is refused unless its reading is a calendar
        % date", here a statement's inline time (did-schema interaction.json
        % states it: "The time names its frame (`frame_id`), except a bare
        % calendar date"). A shared time names its frame on its own
        % document (time_names_frame_unless_date there).
        if t.inline
            frameUnlessDate(doc, t, ruleName, className, 'inline ');
        end
    case 'time_names_frame_unless_date'
        % [every time names its frame] (a `time_reference` document) and
        % [a relation's time names its frame] (Jess Haley, 2026-12-29: a
        % directed relation's inline time, when it has one): see the
        % header. A document with no inline time, that is not itself a
        % time, has no time to name a frame for (a timeless relation).
        if any(strcmp(chain, 'time_reference'))
            frameUnlessDate(doc, t, ruleName, className, '');
        elseif t.inline
            frameUnlessDate(doc, t, ruleName, className, 'inline ');
        end
    case 'clock_owner_with_inline_time'
        % did-schema interaction.json and directed_relation.json
        % `clock_owner_id`: "For an inline `time_reference` only" ([frame
        % lives on the time]); a shared time names its owner on its own
        % document. The rule name is Proposed (not decided).
        if ~t.inline && hasEdge(doc, 'clock_owner_id')
            violated(ruleName, className, sprintf( ...
                ['the %s names a `clock_owner_id` but has no inline ' ...
                 '`time_reference`: the owner of a shared time is an edge of the ' ...
                 'shared `time_reference` document.'], className));
        end
    case 'origin_relation_with_frame_or_origin'
        % Decided by Jess Haley, 2026-12-02 [a bare date-time has no frame and
        % no origin relation], amending [a time states its relation to its
        % origin]: "origin_relation is required only when a time has a frame
        % or an origin"; a date-time reading with no stated origin is written
        % with neither. The relation is the time's own (`time_reference`
        % block) or its inline time's; the edges are the document's.
        anchored = hasEdge(doc, 'frame_id') || hasEdge(doc, 'origin_id');
        stated = hasOriginRelation(doc);
        if anchored && ~stated
            violated(ruleName, className, ...
                ['the time names a `frame_id` or an `origin_id`, so it states its ' ...
                 '`origin_relation` (what any number counts from).']);
        elseif ~anchored && stated
            violated(ruleName, className, ...
                ['the time names neither a `frame_id` nor an `origin_id`, so it has ' ...
                 'no origin to relate to: leave `origin_relation` out (a bare date-time).']);
        end
end
end

function frameUnlessDate(doc, t, ruleName, className, which)
% [every time names its frame]: the time T (DOC's own, or its inline time,
% whose edges are DOC's) names a `frame_id`, unless its reading is a date:
% at least one end is given and every end given is a `datetime` cell
% (private/timeReading's 'absolute'). A time with no reading, or with a
% `seconds` reading, has nothing but its frame to place it.
if hasEdge(doc, 'frame_id')
    return;
end
if t.hasReading && all(strcmp(t.kinds, 'absolute'))
    return;
end
if any(strcmp(t.kinds, 'relative'))
    got = 'a relative reading (`seconds`)';
elseif t.hasReading
    got = 'a reading that is not a date';
else
    got = 'no reading';
end
violated(ruleName, className, sprintf( ...
    ['the %s''s %stime names no frame (`frame_id`) and has %s: a time names ' ...
     'its frame (an epoch, the session, a study or the dataset) unless its ' ...
     'reading is a date (`datetime`).'], className, which, got));
end

function tf = hasOriginRelation(doc)
% an `origin_relation` term on the time: the flat document's own (a shared
% time; only a time declares the field), or its inline `time_reference`
% struct's
tf = (isfield(doc, 'origin_relation') && ~isBlankValue(doc.origin_relation)) ...
    || (isfield(doc, 'time_reference') && isstruct(doc.time_reference) ...
        && isscalar(doc.time_reference) && isfield(doc.time_reference, 'origin_relation') ...
        && ~isBlankValue(doc.time_reference.origin_relation));
end

function readingEndNotBeforeStart(t, ruleName, className)
% [interval ends are inclusive]: `end` is the last instant the time covers,
% so end == start (an instant read as an interval) is allowed and only an
% end strictly before the start is refused. A date's end covers its last
% unit at its precision ("a date's last day at its precision"), so it is
% compared by the last instant it covers against the first its start
% covers. A start and an end of different kinds, a cell that cannot be read,
% and a date pair of which one is an instant and the other local wall-clock
% time ("comparable only with readings on that clock") are not compared.
if size(t.cells, 1) < 2
    return;
end
s = t.cells{strcmp(t.cells(:, 1), 'start'), 2};
e = t.cells{strcmp(t.cells(:, 1), 'end'), 2};
ks = t.kinds{strcmp(t.cells(:, 1), 'start')};
ke = t.kinds{strcmp(t.cells(:, 1), 'end')};
if ~strcmp(ks, ke) || isempty(ks)
    return;
end
if strcmp(ks, 'relative')
    t0 = double(s.seconds);
    t1 = double(e.seconds);
    if isscalar(t0) && isscalar(t1) && t1 < t0
        violated(ruleName, className, sprintf( ...
            '`value.end` (%g s) is before `value.start` (%g s).', t1, t0));
    end
    return;
end
rs = did2.build.datetimeReading(s);
re = did2.build.datetimeReading(e);
if ~rs.ok || ~re.ok || rs.instant ~= re.instant || isnan(rs.first) || isnan(re.after)
    return;
end
% the end's AFTER is the first instant after its last unit, so the end covers
% nothing at or after the start exactly when it is not later than the
% start's FIRST. Compared as days and seconds of the day (a second counted
% from 1970 keeps only about 0.2 us), to well under a microsecond, so an end
% equal to its start is never refused by rounding
gap = (re.afterDay - rs.firstDay) * 86400 + (re.afterSecond - rs.firstSecond);
if gap <= 1e-9
    violated(ruleName, className, sprintf( ...
        '`value.end` (%s) is before `value.start` (%s).', re.text, rs.text));
end
end

function oneKindCell(cache, className, doc, ruleName)
% one_kind_cell (see the header): the value cells the flat DOC holds are at
% most one, and that one is the cell the schema declares for the document's
% value kind. A cell is a top-level field named `value` or named for a value
% kind (a class descending from `value`); a cell embedded in another (a
% dose's ingredient `mass`) is part of that cell, not a second.
kind = '';
if isfield(doc, 'document_class') && isstruct(doc.document_class) ...
        && isfield(doc.document_class, 'superclasses')
    kind = cache.documentValueKind(className, ...
        superclassNames(doc.document_class.superclasses));
end
[want, ~, owner] = cache.valueCellField(className, kind);
named = kind;
if isempty(named)
    named = owner;
end
found = {};
names = setdiff(fieldnames(doc), {'document_class', 'depends_on', 'files', 'file'}, 'stable');
for k = 1:numel(names)
    if strcmp(names{k}, 'value') || isValueKindName(cache, names{k})
        found{end+1} = names{k}; %#ok<AGROW>
    end
end
expected = want;
if isempty(want)
    % no value kind in the chain declares a cell: nothing to match (a class
    % that declares the rule but takes no value kind is the schema's error,
    % did-schema validate_v_eta R14)
    return;
end
if numel(found) > 1
    violated(ruleName, className, sprintf( ...
        ['a statement holds exactly one kind cell, `%s` (its value kind "%s"); ' ...
         'this document holds %d: %s.'], expected, named, numel(found), ...
        strjoin(strcat('`', found, '`'), ', ')));
end
if numel(found) == 1 && ~strcmp(found{1}, expected)
    violated(ruleName, className, sprintf( ...
        ['the kind cell must match the value kind "%s" (`%s`); this document ' ...
         'holds `%s`.'], named, expected, found{1}));
end
end

function names = superclassNames(sc)
% the class_name of each entry of a document_class.superclasses list
names = {};
if isempty(sc)
    return;
end
if iscell(sc)
    items = sc(:)';
else
    items = num2cell(sc(:)');
end
for k = 1:numel(items)
    if isstruct(items{k}) && isfield(items{k}, 'class_name')
        names{end+1} = char(items{k}.class_name); %#ok<AGROW>
    end
end
end

function tf = isValueKindName(cache, name)
% is NAME the name of a value kind (a class descending from `value`)
tf = ~strcmp(name, 'value') && cache.hasClass(name) ...
    && any(strcmp(cache.superclasses(name), 'value'));
end

function groups = canonicalSlotGroups(cache)
% the slot names of each several-slot cell: the `canonical` list of every
% value class that lists more than one (read from the schema, so a renamed or
% added slot follows it: a concentration's, a gain's decibels and ratio
% (did-schema gain.json [gain takes a ratio])), and an amount per body mass's
% three slots (did-schema dose.json)
groups = {{'grams_per_gram', 'liters_per_gram', 'moles_per_gram'}};
cache.loadAllSchemas();
names = cache.loadedClasses.keys();   % sorted: the groups come in a fixed order
for k = 1:numel(names)
    slots = canonicalFieldNames(cache.loadedClasses(names{k}));
    if numel(slots) > 1 && isValueKindName(cache, names{k})
        groups{end+1} = slots; %#ok<AGROW>
    end
end
end

function names = canonicalFieldNames(c)
% the `field` of each entry of class struct C's `canonical` list
names = {};
if ~isstruct(c) || ~isfield(c, 'canonical') || isempty(c.canonical)
    return;
end
defs = c.canonical;
if isstruct(defs); defs = num2cell(defs); end
for k = 1:numel(defs)
    if isstruct(defs{k}) && isfield(defs{k}, 'field')
        names{end+1} = char(defs{k}.field); %#ok<AGROW>
    end
end
end

function oneCanonicalSlot(cache, v, ruleName, className)
% every struct in V (walked through struct arrays and sub-structs) fills at
% most one slot of each several-slot group
slotWalk(v, 'value', canonicalSlotGroups(cache), ruleName, className);
end

function slotWalk(x, where, groups, ruleName, className)
if ~isstruct(x) || isempty(x)
    return;
end
names = fieldnames(x);
for e = 1:numel(x)
    w = where;
    if numel(x) > 1; w = sprintf('%s(%d)', where, e); end
    for g = 1:numel(groups)
        filled = groups{g}(cellfun(@(f) isfield(x(e), f) && ~isAbsent(x(e).(f)), groups{g}));
        if numel(filled) > 1
            violated(ruleName, className, sprintf( ...
                ['`%s` fills %d canonical slots (%s): a value is stated in exactly ' ...
                 'one canonical slot, the one its source unit converts to.'], ...
                w, numel(filled), strjoin(filled, ', ')));
        end
    end
    for n = 1:numel(names)
        slotWalk(x(e).(names{n}), [w '.' names{n}], groups, ruleName, className);
    end
end
end

function osmolaritySlot(cache, v, ruleName, className)
% a formulation's osmolarity fills no concentration slot but `osmolar`
if ~isstruct(v) || ~isfield(v, 'osmolarity') || isAbsent(v.osmolarity) || ~isstruct(v.osmolarity)
    return;
end
if ~cache.hasClass('concentration')
    return;
end
% the concentration cell's slots only: the other several-slot groups
% (canonicalSlotGroups) are not an osmolarity's
other = setdiff(canonicalFieldNames(cache.getClass('concentration')), {'osmolar'}, 'stable');
o = v.osmolarity;
filled = other(cellfun(@(f) isfield(o, f) && ~isAbsent(o.(f)), other));
if ~isempty(filled)
    violated(ruleName, className, sprintf( ...
        ['`value.osmolarity` fills %s: an osmolarity is stated in the `osmolar` ' ...
         'slot only.'], strjoin(filled, ', ')));
end
end

function violated(ruleName, where, message)
error('did2:build:ruleViolated', '%s (%s): %s', ruleName, where, message);
end
