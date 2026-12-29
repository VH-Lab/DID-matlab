% +convert  did_v1 -> V_eta document conversion utilities.
%
%   The +convert subpackage migrates did_v1 document bodies to the V_eta
%   schema (did-schema schemas/V_eta). It holds the dispatcher, the
%   per-document migrators, the batch post-passes that need a whole corpus,
%   and the legacy-database readers.
%
%   THE TARGET. V_eta is the only migration target of v1_to_v2 (and its
%   TargetVersion default); it routes through +migrators_j. The 'V_epsilon'
%   and 'V_zeta' targets and their +migrators_e / +migrators_i packages were
%   deleted with did-schema's older schema sets (OPEN_WORK #128,
%   2026-10-21). See v1_to_v2's own help.
%
%   STATEMENTS. A V_eta statement's class is its direction (`observation`,
%   `assertion`, `manipulation`, `calculation`) and its value kind (`voltage`,
%   `term`, `dose`, ...) is a mixin in `superclasses`; the only named
%   statement classes are the eight vision calculators. A joined
%   '<kind>_<direction>' name is not a class: statementKind reads one from
%   old-vintage input, and nothing writes one
%   (tests/+did2/+unittest/testNoOldLeafNames.m).
%
%   Dispatcher and per-document steps
%     v1_to_v2           - dispatcher and CLI entry point. Accepts one or
%                          more did_v1 bodies (struct, struct array, cell
%                          array, or JSON string) and returns a result
%                          struct with `migrated`, `quarantine` and
%                          `summary` fields (plus the audit censuses).
%     universalRenames   - the cross-cutting did_v1 renames applied before
%                          any migrator of a class NOT yet switched to raw
%                          v1 (deleted once the last class has switched,
%                          [migrators read raw v1]).
%     rawV1Classes       - the classes whose migrator reads the RAW v1
%                          document (no universalRenames, no superclass
%                          migrators); one family at a time.
%     jrclustSettingsNameDropped - a raw v1 jrclust_clusters without its
%                          ndi_document.name ([jrclust settings-file name
%                          dropped]: the settings-file name is not carried).
%     isOntologyLabelClass - true for a label document under either class
%                          name (`ontologyLabel`, `ontology_label`); the one
%                          place DID-matlab decides it.
%     +v1read            - shared raw-v1 reading helpers: readDependsOn,
%                          readBase, readApp, readStamp. They read v1 as the
%                          NDI templates define it and drop nothing.
%     +roundtrip         - the round trip of a switched class
%                          ([migration reliability practices] (a)): check
%                          rebuilds the v1 document from the emitted v2
%                          documents with the class's inverse and compares.
%     isAlreadyTarget    - true when a body is already stamped did_v2 (a
%                          stamp check), so a re-run skips it.
%     schemaVersionRank  - where a schema version sits in the did_v1 ->
%                          V_eta line.
%     statementKind      - the direction class and value kind of a statement.
%     mintId             - the id of a document the migration mints, derived
%                          from its source id and role (deterministic).
%     fromV1Database     - end-to-end orchestrator: reads a v1 database
%                          (file -> sqliteV1, directory -> dumbJsonV1),
%                          runs v1_to_v2 with its default TargetVersion,
%                          writes the successes into a fresh
%                          did2.database.sqlitedb and the quarantine to
%                          <dst>.quarantine.json, with the run's
%                          migration record.
%     carryUnchangedAsV1 - before a DID-side caller stores a batch: each
%                          document pass 1 passed through unchanged becomes
%                          its v1 source, stamped did_v1 (as NDI-matlab's
%                          ndi.migrate.internal.carryUnchangedAsV1 does).
%     migrationReport    - the run's report: every gap (a required field
%                          the source never stated) and carry, by document;
%                          the validator reads the gaps there.
%     carryElementSubject, carriedElementSubject
%                        - a migrated element's v1 subject held in the
%                          report's carried fields (carry-172), written by
%                          NDI-matlab's second pass and read back by the
%                          round trip.
%     migrationRecord    - the run's `migration` document and its report,
%                          a JSON file attached as an opaque_body.
%
%   Shared helpers used by migrators
%     toCanonical (the one unit conversion: a number in a source unit to its
%     value kind's canonical unit, by the term registry's canonical_unit and
%     factor; [units convert through the registry], did-schema #602),
%     axisKey, axisTerm, channelType, epochIndex,
%     ethicsJurisdiction, registeredTerm, reportNote, mintSessionDuring,
%     stimulusPresentationSpecs (the batch's presentation settings, loaded
%     by v1_to_v2), tuningBatchIndex (the classes, responses and
%     presentations the tuning and response migrators read, loaded by
%     v1_to_v2), tuningNames (the one v1 <-> v2 name table for tuning
%     properties and settings), tuningStimids (a tuning curve's stimids
%     rebuilt), tuningBestValues (the value a tuning curve's `best`
%     selection chose, read from its log), tuningStatedValues (the number
%     a tuning curve's exact_number selection fixes a property at),
%     tuningLabelNote (a tuning curve's v1 display label, a carried
%     field of the migration report), tuningAxisNamingCounts (the run's count of
%     raw tuning curves named from their v1 label), inputEdgeNames (input edge names
%     rebuilt from their classes), isSpikeTimesObservation (a unit's
%     per-epoch spike-times observation, the input a stimulus response is
%     computed from: the spike-time variable and a sorted-unit subject),
%     hasSpikeTimesVariable (an observation of the spike-time variable, a
%     unit's train or a probe's spike-time recording), isSortedUnitEntity
%     (a cell or Group entity), regionPart, regionPartIds (a region part's documents,
%     their ids computed from (subject, region, side); NDI-matlab's
%     pathSPromotion takes its part ids from regionPartIds too),
%     lateralityOf (is a location term a side, read from its node),
%     bathTermCorrections (a v1 bath mixture table's chemical and unit
%     terms through the decided correction tables, and back)
%
%   The time model (did-schema #306, #449; did2.schema.cache/hasTimeModel).
%   The writers write only its shape
%     timeModel        does the schema declare it?
%     epochTime        an epoch's time on one v1 clock (shared by id)
%     sessionTime      a session's one time ("during the session")
%     epochDuringTime  an epoch's time with no reading ("during the epoch")
%     isoOfDatenum     a v1 datenum as an ISO 8601 date-time, exactly
%     keepTimesOnce    one copy of each shared time in a batch
%     originRelation   the origin_relation term ("within" from migration)
%
%   Batch post-passes (run over a migrated batch, after v1_to_v2; each
%   carries a BATCH-PASS declaration read by tools/batch_pass_declarations.py)
%     epochMint, foldGenericFiles, resolveCalculationTimes, resolveClockAlignment,
%     resolveDatasetEntities, resolveDeferredBaths, resolveEpochProbemap,
%     resolveOpenmindsCitations, resolveRegionParts, resolveResponseParameters,
%     resolveValidIntervals
%     (census only)
%     citationGraphDifferences - where an openMINDS dataset graph's v2
%                        documents differ from its metadata_editor form's
%                        (resolveOpenmindsCitations drops a graph that
%                        matches, [metadata editor graph compared with its
%                        form])
%
%   Subpackages
%     +migrators_j     - the did_v1 -> V_eta per-document migrators, one file
%                        per v1 class.
%                        Its Contents.m carries a GENERATED roster of every
%                        migrator (tools/check_migrator_roster.py).
%     +v1read          - reading helpers each migrator calls on the raw v1
%                        document (base, depends_on, app, the element_epoch
%                        clocks, the ngrid block). There is no +migrators
%                        package and no superclass migrator ([early migration
%                        pieces fixed] (1), Jess Haley, 2026-10-26).
%     +entities        - shared emitters for the entity tier (entityDoc,
%                        relationDoc, orgFor, ...).
%     +readers         - pure-read entry points for the two v1 DID
%                        storage formats. sqliteV1 reads the legacy
%                        did.implementations.sqlitedb docs.json_code
%                        column; dumbJsonV1 walks a
%                        did.implementations.matlabdumbjsondb tree
%                        and returns the latest version of every
%                        Object_id_*_v#####.json file.
%
%   See also: did2.convert.v1_to_v2, did2.build.statement.
