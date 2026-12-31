#!/usr/bin/env python3
"""Render the corpus census from the per-corpus *-summary.json reports.

WHY THIS IS A FILE AND NOT A YAML HEREDOC
-----------------------------------------
This digest shipped broken twice, and both times the reason was that it lived
inside a `run:` block in test-code.yml where nothing could execute it except a
full ~3-hour corpus run:

  1. It printed "0 empty required edges, 0 vacuous required fields" without
     printing `total_docs`, so a census that inspected NOTHING was
     indistinguishable from one that found nothing wrong -- the very bug
     `silentLoss` itself had shipped with.

  2. It did `dict[:10]`. MATLAB's `jsonencode` writes a ONE-ELEMENT struct array
     as a bare object rather than a one-element array, so a report with exactly
     one offending row arrives as a dict. That killed run #256 mid-corpus and
     cost the two largest corpora their output.

Neither defect was reachable by any test while the code lived in YAML. As a
module it is importable, and tests/test_census_digest.py exercises both shapes
in under a second.

Usage:
    python3 tools/census_digest.py <reports-dir> [<reports-dir> ...]

Exits non-zero if any report could not be rendered -- but only AFTER every
readable report has printed. A digest that cannot read its input must say so;
it must not also destroy the data it could read.
"""

import json
import os
import re
import sys
import textwrap
import traceback

# Sentinel placed in the `failed` list when the digest found no reports at all.
# ZERO REPORTS IS A FAILURE OF THE INSTRUMENT, NOT A CLEAN RUN. It used to
# return `(lines, [])` -- so run #3's census job printed "NO CORPUS REPORTS
# FOUND" and went GREEN, and six corpora that had run for over an hour
# reported nothing at all. A digest with no input has not agreed with the
# corpora; it has not read them.
MISSING_REPORTS = "<no *-summary.json found>"

# The digest's second non-zero exit, and the only one that is a claim about the
# MIGRATION rather than about the digest's own input. See epoch_populations()
# for what makes the figures it compares commensurable; the short version is
# that every figure in the set counts `epoch` documents in the batch AFTER
# did2.convert.epochMint has run, so they cannot legitimately differ. If they
# do, epochs were minted and then lost, and that is worth a red job.
EPOCH_POPULATIONS_DISAGREE = "<epoch document populations disagree>"

# The rig file pattern check (did-schema did_v2_go_forward_class_audit.md, Jess
# Haley, 2026-12-11 [one defined file pattern syntax]: "a corpus run fails if a
# translated pattern selects a different file set than v1 did"; [epochs are
# equal stems]: the check covers v1's epochs too). The corpus drivers assert it;
# the digest renders it and fails on the same condition, so a report read on
# its own says the same thing the test said.
RIG_FILE_PATTERNS_DIFFER = "<translated rig file patterns do not select v1's files and epochs>"

# --- THE BATCH POST-PASS CENSUS, ARMED (2026-08-11) -----------------------
#
# Four sentinels rather than one, because the four conditions have four
# different severities, four different triages and four different fixes, and a
# single sentinel would make them read as one number. See pass_census_gate for
# the per-condition justification and for the precondition measured before each
# was armed.
#
# EVERY ONE OF THESE WAS MEASURED AT 0 BEFORE IT WAS ARMED. Arming a gate onto
# a non-zero count turns CI red for a condition nobody has triaged, which is the
# opposite of catching an error fast: it trains a reader to ignore the job.
UNMEASURED_PASSES = "<batch post-pass(es) run and are measured by nothing>"
UNRENDERED_PASSES = "<batch post-pass report(s) carried and rendered nowhere>"
STALE_PASS_TABLE = "<render table names a pass no call site composes>"
PASS_SET_NOT_DERIVED = "<batch post-pass expected set NOT DERIVED>"


def aslist(v):
    """Normalise MATLAB's array-or-object encoding to a list.

    `jsonencode` emits a 1-element struct array as a bare object and a 2+
    element one as an array, so any list-shaped field can arrive either way.
    Every list-shaped read goes through here -- not just the field that
    happened to break once.
    """
    if v is None:
        return []
    if isinstance(v, dict):
        return [v]
    if isinstance(v, list):
        return v
    return [v]


# The batch post-passes a V_eta corpus run is expected to have executed, in the
# order the harness runs them. This list IS the denominator for the post-pass
# block: every entry prints a line whether or not the report carries it, so
# "the pass ran and changed nothing" and "the pass was never wired into the run
# that produced this report" are different output rather than the same silence.
#
# THAT DISTINCTION IS WHY THIS BLOCK EXISTS. `did2.convert.resolveSessionAnchors`
# was built and left uncalled, and no corpus artifact said so, because a pass
# that is not called writes nothing anywhere. `epoch_mint` was the sibling case:
# it WAS wired and WAS persisted into every report from the day it landed -- and
# this digest did not render it, so the number reached the artifact and stopped
# there. A measurement nobody can see without downloading a zip is the
# write-only condition this whole file exists to remove.
#
# (field-in-report, MATLAB function, [(report key, label), ...] to print)
POST_PASSES = [
    # ---------------------------------------------------------------------
    # THE TWO PASSES THAT RAN FOR MONTHS AND REPORTED NOTHING.
    #
    # Both mutate the corpus and neither attached a report until 2026-08-11, so
    # `runBatchPass.m:63`'s claim that "every pass in did2.convert assigns its
    # report to RESULT unconditionally" was false for exactly these two and
    # nothing checked it. Field names below are read from the report structs,
    # not from a plan document -- inventing them is the V_alpha failure this
    # repository exists to stop.
    # ---------------------------------------------------------------------

    # READ `quarantine_inspected` AND `deferred_baths_seen` TOGETHER. "0 seen of
    # a large quarantine" is a fact about the input; "0 of 0" is a corpus with
    # nothing quarantined. They are not the same reading and only one of them
    # says anything about this pass.
    #
    # THE FIVE REFUSAL CAUSES ARE NEVER COLLAPSED INTO `refused_total`. Only
    # `refused_element_not_in_batch` is the designed outcome -- it is exactly
    # `did2:convert:noSubjectForElement` and nothing else. The other four each
    # mean something went wrong, and before this pass reported they were one
    # bare `catch` whose body was two comment lines, so "resolved every deferred
    # bath" and "resolved none, every element missing" read identically in every
    # corpus run to date.
    ("deferred_bath_resolution", "did2.convert.resolveDeferredBaths", [
        ("quarantine_inspected", "quarantined document(s) inspected  <- THE DENOMINATOR"),
        ("deferred_baths_seen", "of those, deferred baths  <- 0 of 0 is not 0 of many"),
        ("migrated_indexed", "migrated document(s) indexed"),
        ("elements_indexed", "  elements in the index"),
        ("lineage_edges_indexed", "  lineage edges in the index"),
        ("index_documents_unreadable", "  UNREADABLE while indexing"),
        ("baths_resolved", "baths RESOLVED"),
        ("bodies_assembled", "  bodies assembled"),
        ("documents_appended", "  documents appended"),
        ("assembled_bodies_quarantined", "  assembled then QUARANTINED"),
        ("quarantine_before", "quarantine before"),
        ("quarantine_after", "  after"),
        ("refused_total", "REFUSED (total; the five causes below are never summed into it)"),
        ("refused_element_not_in_batch", "  element not in batch (the DESIGNED outcome)"),
        ("refused_body_unreadable", "  body unreadable"),
        ("refused_no_stimulus_element_id", "  no stimulus_element_id"),
        ("refused_bath_assembly_failed", "  bath assembly failed"),
        ("refused_unexpected_error", "  UNEXPECTED error"),
        # [one bath shape] (Jess Haley, 2026-10-27): the stimulator link and the
        # epoch hand-off. baths_with_instrument counts the baths resolved here;
        # did2.convert.epochMint may still carry them (its bath_anchors_* rows).
        ("baths_with_instrument", "baths resolved WITH the stimulator as instrument_id (epochMint may still carry them)"),
        ("baths_without_epoch_string", "  no epoch string: session anchor kept"),
        ("bath_clocks_from_element_epoch", "  clock read from the stimulator's element_epoch"),
        # [bath clock from the ingested epoch table] (Jess Haley, 2026-12-18)
        ("bath_clocks_from_epochtable", "  clock read from the ingested epoch table"),
        ("bath_clocks_defaulted", "  clock defaulted to dev_local_time (reads 0 since carry-157)"),
        # [one-reading quick answers] Q2 (Jess Haley, 2026-10-26): a bath whose
        # epoch has no clock record for its stimulator is carried as v1
        ("baths_carried_no_clock", "baths CARRIED as v1: epoch has no clock record (carry-157)"),
        # [Dab bath units are Dabrowska's] (Jess Haley, 2026-11-03): a bath with
        # a mixture row in "osm" or "saturation" is carried as v1
        ("baths_carried_unread_unit", "baths CARRIED as v1: a row in osm / saturation (carry-155)"),
        # [bath terms checked, unregistered baths carried] (Jess Haley,
        # 2026-11-30): a bath naming a term the registry does not hold
        ("baths_carried_unregistered_term", "baths CARRIED as v1: a term the registry does not hold"),
        ("bath_anchors_no_time", "  'no_time' clock: session anchor kept"),
        ("bath_anchors_handed_over", "anchors handed to epochMint for their epoch"),
    ]),

    # VH-Lab/DID-matlab #488 ([duplicate parts merged in DID], [part re-keyed
    # when its side arrives], [region part ids computed], Jess Haley,
    # 2026-11-17 / 2026-11-19; [side said about its region], 2026-11-25): the
    # copies of one region part merged to the earliest source's; a side
    # another document gives is left where it is, counted. READ
    # `region_part_documents_seen` and `side_observations_seen` BESIDE what
    # was done: 0 merged of 0 seen is a corpus with no body-site treatment.
    ("region_part_resolution", "did2.convert.resolveRegionParts", [
        ("documents_inspected", "documents inspected  <- THE DENOMINATOR"),
        ("documents_unreadable", "UNREADABLE"),
        ("region_part_documents_seen", "region-part documents (part, kind, laterality, part_of)"),
        ("parts_seen", "  region part entities"),
        ("duplicate_ids", "ids held by more than one copy"),
        ("duplicate_copies_dropped", "  copies dropped (the earliest source's kept)"),
        ("duplicate_copies_differing", "  copies that STILL DIFFER (kept the first)"),
        ("side_observations_seen", "side observations (a side another document gives)"),
        ("side_observations_not_co_anchored", "  side site observations with no manipulation (a probe's; left)"),
        # [side said about its region] (Jess Haley, 2026-11-25): a side
        # another document gives is never attached to a part; counted
        ("sides_not_attached", "  sides NOT ATTACHED (each stays a site observation)"),
        ("sides_not_attached_subject_has_one_unsided_part", "    of them: subject has exactly one unsided part (the old rule attached these)"),
        ("documents_removed", "documents removed"),
        ("migrated_before", "batch before"),
        ("migrated_after", "  after"),
    ]),

    # `documents_removed_unattributed` IS A GATE AND MUST READ 0. It is the keep
    # mask's removal count minus the three named reasons, so a non-zero value is
    # a document deleted with no stated cause.
    #
    # READING INSTRUCTION: `documents_unreadable > 0` demotes
    # `membership_dropped_child_absent` to an UPPER BOUND. The pass decides that
    # edge on absence from an id index, so a document it could not read is a
    # child it cannot see -- and absence of evidence becomes a deletion.
    ("dataset_entity_resolution", "did2.convert.resolveDatasetEntities", [
        ("documents_inspected", "document(s) inspected  <- THE DENOMINATOR"),
        ("documents_unreadable", "  UNREADABLE (see the note: this bounds the prune below)"),
        ("dataset_entities_seen", "`dataset` entities seen"),
        ("distinct_dataset_ids", "  distinct ids among them"),
        ("duplicates_dropped_poorer_richness", "DEDUP: poorer duplicate dropped"),
        ("duplicate_ties_incumbent_kept", "  ties kept by FILE ORDER alone"),
        ("membership_relations_seen", "PRUNE: membership relations seen"),
        ("membership_kept_child_present", "  kept, child present"),
        ("membership_kept_child_in_another_shard", "  kept, child in ANOTHER SHARD (session context)"),
        ("context_ids", "  context session ids given (0 = whole-dataset run)"),
        ("membership_dropped_child_absent", "  DROPPED, child absent  <- upper bound if any doc was unreadable"),
        ("membership_dropped_no_child_edge", "  DROPPED, no child edge at all"),
        ("session_entities_dropped_dataset_id", "SESSION ENTITY under a dataset's own id: dropped (the dataset is that id's entity)"),
        ("dataset_local_identifier_from_session", "  its reference became the dataset's local_identifier"),
        ("dataset_local_identifier_conflicts", "  CONFLICT: the dataset already had a different local_identifier (kept)"),
        ("migrated_before", "migrated before"),
        ("migrated_after", "  after"),
        ("documents_removed", "documents REMOVED"),
        ("documents_removed_unattributed", "  UNATTRIBUTED -- a gate; must read 0"),
    ]),

    # TEAM DECISION 2026-08-11 ("Do B"): assemble the openMINDS dataset CITATION
    # graph into the entity tier, rather than accept the loss or require a
    # metadata_editor document.
    #
    # READ `openminds_documents_seen` FIRST. It is the denominator and it is
    # ROUTINELY 0: the pass's own header records corpus run 31441923369 as 1
    # graph-without-editor, 1 editor-without-graph and 4 NEITHER, so four of six
    # corpora can produce an entirely zero block that says nothing whatever
    # about whether the assembly works. The METADATA TIER section above counts
    # the same class from the v1 SOURCE census and is the place to look when
    # this is 0.
    #
    # TWO SUMS HOLD BY CONSTRUCTION and are the cheapest defect check here:
    #     components_seen  == planned + without_dataset_version
    #     components_planned == consumed + dropped_as_derived + withheld
    #                           + reverted_on_validation
    # Every component takes exactly one of those exits (resolveOpenmindsCitations
    # .m:380-455), so a violation is a counter that stopped being incremented,
    # not a corpus fact.
    ("openminds_citations", "did2.convert.resolveOpenmindsCitations", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("openminds_documents_seen", "`openminds` documents  <- THE DENOMINATOR"),
        ("openminds_components_seen", "connected components of them"),
        ("dataset_versions_seen", "DatasetVersion roots seen"),
        ("dataset_versions_superseded_by_newer", "  superseded by a newer root"),
        ("components_without_dataset_version", "components with NO root (untouched)"),
        ("components_planned", "components PLANNED"),
        ("components_consumed", "  CONSUMED"),
        ("components_withheld", "  WITHHELD (orphan guard, or unplaced below)"),
        # [generic stage is lossless] (Jess Haley, 2026-10-25): of the withheld,
        # those holding an author's second affiliation, which has no place;
        # their openminds documents are carried as v1.
        ("components_withheld_unplaced", "    of those: unplaced affiliations, CARRIED AS v1"),
        # [metadata editor graph compared with its form] (Jess Haley,
        # 2026-11-20): a graph beside its dataset's metadata_editor form is
        # dropped when it matches what the form produced, carried as v1 when
        # it differs (carry-174). The forms are read from pass 1's
        # source_outputs, whose row count is their denominator.
        ("components_withheld_differing_from_form", "    of those: graph DIFFERS from its form, CARRIED AS v1 (carry-174)"),
        ("differing_form_carried_as_v1", "      of those: the form itself is carried as v1"),
        ("graph_documents_carried_differing", "      their openminds DOCUMENTS carried"),
        # [several metadata forms are malformed] (Jess Haley, 2026-11-25): a
        # dataset with more than one metadata_editor form: every form and its
        # graph carried as v1, the dataset named in malformed_datasets.
        ("components_withheld_several_forms_malformed", "    of those: the dataset has SEVERAL FORMS (malformed), CARRIED AS v1"),
        ("graph_documents_carried_malformed", "      their openminds DOCUMENTS carried"),
        ("components_dropped_as_derived", "  DROPPED: graph matches its form (derived)"),
        ("graph_documents_dropped_as_derived", "    their openminds DOCUMENTS dropped (ids an accepted loss)"),
        ("source_outputs_read", "pass-1 source_outputs rows read  <- THE FORMS' DENOMINATOR"),
        ("forms_seen", "  metadata_editor forms among them"),
        ("forms_converted", "    converted"),
        ("forms_carried_as_v1", "    carried as v1"),
        ("forms_without_dataset_id", "    with no document in the batch (not keyed)"),
        ("datasets_with_several_forms", "  datasets with SEVERAL forms (MALFORMED; must read 0 on the corpora)"),
        ("forms_in_datasets_with_several_forms", "    their forms (all carried as v1)"),
        ("components_compared_with_form", "components compared with their dataset's form"),
        ("components_without_form", "components with no form (converted as before)"),
        ("form_graph_facts_compared", "  facts compared, form and graph together"),
        ("components_reverted_on_validation", "  REVERTED (a body failed validation)"),
        # A DOCUMENT count, not a component count. One component is typically
        # many documents (a person alone is five), so this must not be read
        # beside the component rows as though they shared a unit.
        ("documents_consumed", "source DOCUMENTS consumed (not components)"),
        ("datasets_emitted", "dataset entities emitted"),
        ("persons_emitted", "person entities emitted"),
        ("persons_id_preserved", "  with the source id preserved"),
        ("organizations_emitted", "organization entities emitted (deduped by name)"),
        ("organizations_id_preserved", "  with the source id preserved"),
        ("funding_emitted", "funding entities emitted"),
        ("funding_slots_empty_skipped", "  empty funding slots skipped"),
        ("publications_emitted", "publication entities emitted"),
        ("publications_without_doi_skipped", "  skipped: no DOI in the graph"),
        ("web_resources_emitted", "web_resource entities emitted"),
        ("web_resources_from_iri", "  fullDocumentation from a WebResource IRI"),
        ("web_resources_from_doi", "  fullDocumentation from a DOI identifier"),
        # TERMS inside one dataset entity, not documents. Labelled because the
        # rows around it are document counts and nothing else says so.
        ("experimental_approach_terms_emitted", "experimental_approach TERMS (not documents)"),
        ("relations_emitted", "directed_relation documents emitted"),
        # [copyright from another tool is emitted] (Jess Haley 2026-11-12)
        ("copyright_years_emitted", "copyright year date assertions emitted (schema:copyrightYear)"),
        ("copyright_holders_emitted", "  copyrightHolder relations emitted"),
        ("copyright_unplaced", "Copyright documents with content that has no place (component carried as v1)"),
        # THE LOSSES, WITH NUMBERS ON THEM. Consumed because leaving them would
        # dangle an `openminds_#` edge; not emitted because the entity tier has
        # nowhere to put them. Counted rather than shrugged at, per the brief.
        ("affiliations_beyond_first_dropped", "LOSSY: affiliations after the first"),
        ("contribution_documents_consumed_without_a_home", "LOSSY: Contribution role documents"),
        ("data_type_documents_consumed_without_a_home", "LOSSY: SemanticDataType documents"),
        ("technique_documents_consumed_without_a_home", "LOSSY: technique documents"),
        ("bodies_quarantined", "QUARANTINED bodies"),
        ("documents_appended", "documents appended"),
    ]),
    ("epoch_mint", "did2.convert.epochMint", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("session_documents_seen", "session documents"),
        # THE THREE THAT REACHED THE ARTIFACT AND NOT THE SCREEN until
        # 2026-08-11. `strings_declined` is the one epochMint's own header asks
        # for by name: did2.validate.epochStrings names every source it reads
        # AND every source it declines, so a reader whose source is not wired
        # in "is a number in strings_by_source / strings_declined rather than"
        # a silence -- and that number was not being printed.
        ("documents_with_epoch_id", "documents carrying an epoch string"),
        ("epoch_strings_read", "epoch strings read"),
        ("strings_declined", "  strings DECLINED by the reader"),
        ("strings_declined_distinct", "  distinct declined strings"),
        ("distinct_epoch_id_strings", "distinct id strings"),
        ("distinct_session_epoch_pairs", "distinct (session,id) pairs"),
        ("pairs_minus_strings", "epochs the string key would have FUSED"),
        ("epochs_found_existing", "epochs already present"),
        ("epochs_minted", "epochs minted"),
        # [session membership is stated, not stored]: a minted epoch's
        # `included_in` link to its session (epochSessionLink), counted where
        # membership is stated; LOST is an epoch that is in no session.
        ("epoch_session_links_emitted", "  epoch session links emitted"),
        ("epoch_session_links_lost", "  epoch session links LOST"),
        # [one bath shape]: resolveBathAnchors, epochAnchorFold's DID twin
        ("bath_anchors_handed_over", "bath anchors handed over  <- denominator"),
        ("bath_anchors_on_epoch_time", "  re-pointed at the epoch's time on its clock"),
        ("bath_anchors_carried_no_epoch_time", "  CARRIED (carry-157): the epoch has no one time on its clock"),
        ("bath_anchors_refused_invalid", "  refused: re-pointed anchor did not validate"),
        # [bath clock from the ingested epoch table]: the epoch's time on that
        # clock is minted by resolveEpochProbemap, so the bath waits for it
        ("bath_anchors_waiting_for_ingested_times", "  WAITING for the epoch times resolveEpochProbemap mints"),
        # VH-Lab/DID-matlab#682: a carried bath's region part, kept while a
        # document that stays names it, else dropped with the bath
        ("bath_region_parts_kept_named_elsewhere", "  carried baths' region parts kept: another document names them"),
        ("bath_region_parts_dropped_with_carry", "  carried baths' region parts dropped with the bath"),
        ("skipped_synthetic", "refused: synthetic whole_session_ id"),
        ("skipped_no_session_id", "refused: no base.session_id"),
        ("skipped_no_session_document", "refused: no session document"),
        ("skipped_ambiguous_session", "refused: ambiguous session"),
        ("method_parameters_seen", "method_parameters seen"),
        ("method_parameters_edges_filled", "method_parameters epoch_id filled"),
        ("method_parameters_unresolved", "method_parameters unresolved"),
        # THE INGESTED-METADATA FOLD, added 2026-08-11 with the arming of
        # `daqmetadatareader_epochdata_ingested` -> `acquisition_metadata_file`
        # (TEAM-SIGN-OFF [daq ingested payloads] 2026-08-08). 2,659 documents
        # are in scope: B 1,242 / Dab 1,242 / Soph 175.
        #
        # `metadata_fold_vacuous` LEADS THE GROUP because it is the thing that
        # makes the zeros readable. A corpus holding no
        # `daqmetadatareader_epochdata_ingested` document produces exactly the
        # same all-zero block as one where the fold ran and refused every
        # document, and those are opposite readings. It prints FIRST and it
        # prints unconditionally, so "nothing to do" can never be mistaken for
        # "everything done".
        ("metadata_fold_vacuous", "ingested-metadata fold VACUOUS (no sources)"),
        ("metadata_ingested_seen", "daqmetadatareader_epochdata_ingested seen"),
        ("metadata_ingested_already_folded", "  already acquisition_metadata_file"),
        ("metadata_ingested_edges_stamped", "  epoch_id stamped"),
        ("metadata_ingested_folds_emitted", "FOLDED to acquisition_metadata_file"),
        # NOT a quarantine count and not a refusal: the fold was attempted, the
        # body did not come back out of the re-validation, and the ORIGINAL
        # passthrough is what stayed in the batch. Nothing was lost and nothing
        # was gained, which is a third reading and needs its own row.
        ("metadata_ingested_folds_withheld", "  WITHHELD (fold did not validate)"),
        ("metadata_refused_total", "REFUSED (total)"),
        ("metadata_refused_no_epoch_string", "  no epoch string on the document"),
        ("metadata_refused_no_epoch_document", "  no epoch document for the pair"),
        ("metadata_refused_migrator_declined", "  migrator declined (no reader edge / no bytes)"),
        # THE SECOND ARMED FOLD (#60, 2026-08-17) -- `stimulus_response_scalar`.
        # Rendered as its own block rather than summed into the metadata rows
        # above: the two folds refuse for the same REASONS over different
        # DENOMINATORS, and one shared row would make "273 responses had no
        # epoch document" indistinguishable from "59 metadata readers did".
        # `_vacuous` leads for the same reason it leads there -- a batch with no
        # sources must not read as a batch where everything succeeded.
        ("response_fold_vacuous", "stimulus-response fold VACUOUS (no sources)"),
        ("response_scalar_seen", "stimulus_response_scalar seen"),
        ("response_scalar_already_folded", "  already a calculation (harmonic_component value kind)"),
        ("response_scalar_edges_stamped", "  epoch_id stamped"),
        ("response_scalar_folds_emitted", "FOLDED to a calculation (harmonic_component value kind)"),
        ("response_scalar_folds_withheld", "  WITHHELD (fold did not validate)"),
        ("response_refused_total", "REFUSED (total)"),
        ("response_refused_no_epoch_string", "  no element_epochid on the document"),
        ("response_refused_no_epoch_document", "  no epoch document for the pair"),
        # The migrator's own four guards -- no element_id, an unparseable
        # response_type, no responses.response_real, or an epoch string with no
        # epoch document. A DECLINED fold keeps the passthrough it has today.
        ("response_refused_migrator_declined", "  migrator declined (its own guards)"),
        # THE THIRD ARMED FOLD (#60, 2026-08-20) -- `syncrule_mapping`. Its own
        # block, same reasoning as the two above: the three folds refuse for the
        # same REASONS over different DENOMINATORS, so one shared row would make
        # "2,484 sync mappings had no epoch document" indistinguishable from the
        # metadata and response counts. This fold stamps TWO endpoint edges
        # (epoch_id_1 / epoch_id_2) per source, and its migrator's branch 1
        # emits clock_alignment + two relative_reference bodies.
        ("syncrule_fold_vacuous", "syncrule_mapping fold VACUOUS (no sources)"),
        ("syncrule_seen", "syncrule_mapping seen"),
        ("syncrule_already_folded", "  already clock_alignment"),
        ("syncrule_edges_stamped", "  epoch_id_1/epoch_id_2 stamped"),
        ("syncrule_folds_emitted", "FOLDED to clock_alignment"),
        ("syncrule_folds_withheld", "  WITHHELD (fold did not validate)"),
        ("syncrule_refused_total", "REFUSED (total)"),
        ("syncrule_refused_no_epoch_string", "  no endpoint epoch string"),
        ("syncrule_refused_no_epoch_document", "  no epoch document for an endpoint"),
        ("syncrule_refused_migrator_declined", "  migrator declined (no polynomial / no syncgraph_id)"),
        ("syncrule_refused_unsafe_output", "  unsafe output (id not preserved / undeclared edge)"),
        # [device clocks on one epoch] (3) (Jess Haley, 2026-10-26)
        ("syncrule_endpoint_unplaced", "  an endpoint not placed on its system's reference (carried)"),
        ("syncrule_endpoint_references_minted", "  system references added to an epoch by an endpoint"),
        # ================================================================
        # #2 "MEASURE FIRST" (team 2026-08-20) -- REPORT-ONLY, no fold.
        # Two numbers the epochprobemap-decomposition decision (#60 option B)
        # needs, taken off the batch epochMint already reads and changing no
        # document. The per-count histogram (probemap_rows_by_count) is a struct
        # array, not a row -- rendered by _render_probemap_measurement below and
        # listed in test_batch_pass_wiring.NOT_RENDERED_YET, like strings_by_source.
        #
        # MEASUREMENT 1 -- PROBES-PER-EPOCH. `probemap_vacuous` LEADS for the
        # reason every _vacuous flag here does: a corpus with no
        # epochfiles_ingested makes every number below a zero over a zero
        # denominator. The shape partition (empty / char / non-char) is printed
        # so a struct-shaped probemap -- which cannot be counted for rows -- is a
        # number rather than a silent omission from the totals.
        ("probemap_vacuous", "probemap fan-out: NO epochfiles_ingested IN THIS BATCH"),
        ("probemap_documents_seen", "epochfiles_ingested seen (denominator)"),
        ("probemap_nonempty", "  with a non-empty epochprobemap"),
        ("probemap_empty", "  with an empty/absent epochprobemap"),
        ("probemap_char_shape", "  epochprobemap is a char (serialized)"),
        ("probemap_struct_shape", "  epochprobemap is a struct/non-char (NOT row-counted)"),
        ("probemap_unrecognized_header", "  char without the 5-column header (anomaly)"),
        ("probemap_probe_rows_total", "PROBE ROWS total (the 1->N fan-out)"),
        ("probemap_docs_with_rows", "  documents with >=1 probe row"),
        ("probemap_docs_zero_rows", "  documents with a header but 0 rows"),
        ("probemap_probe_rows_min", "  min probe rows per document"),
        ("probemap_probe_rows_max", "  max probe rows per document"),
        # MEASUREMENT 2 -- #30-OBSERVATION OVERLAP. `overlap_vacuous` LEADS.
        # `recording_obs_epoch_scoped` is the number the decision turns on: a #30
        # observation carries a SESSION anchor, never an epoch one, so it is 0 by
        # construction and there is nothing at the per-epoch level to duplicate.
        # It is MEASURED (by resolving each observation's time_reference_1), not
        # assumed, so a future epoch-scoped observation would move it.
        ("overlap_vacuous", "#30 overlap: NO epochfiles_ingested OR NO #30 obs"),
        ("recording_obs_seen", "#30 recording-observations seen (denominator)"),
        ("recording_obs_session_scoped", "  session-scoped anchor"),
        ("recording_obs_epoch_scoped", "  EPOCH-scoped anchor (0 => nothing to duplicate)"),
        ("recording_obs_anchor_unresolved", "  time_reference_1 unresolved in batch"),
        # The (session, subject) join, with its own reliability denominator. The
        # probemap's subjectstring is a v1 subject local id; matching it to a
        # migrated subject document's local_identifier can fail on real data, so
        # matched/unmatched is printed and covered/uncovered is over the MATCHED
        # strings only. `unmatched` > 0 means the subject-level overlap could not
        # be computed for those strings -- named, not hidden in a 0.
        ("probemap_subject_attributions", "probemap subject attributions (distinct/doc)"),
        ("probemap_distinct_subject_strings", "  distinct subjectstrings"),
        ("probemap_subject_strings_matched", "    matched to a subject document"),
        ("probemap_subject_strings_unmatched", "    UNMATCHED (join not possible)"),
        ("probemap_epoch_subject_covered", "  (session,subject) already covered by a #30 obs"),
        ("probemap_epoch_subject_uncovered", "  (session,subject) NOT covered by a #30 obs"),
        ("mint_quarantined", "QUARANTINED by the mint"),
        # THE ARMING PATH, added 2026-08-12 with the 1 -> N rebuild. The old
        # arming unwrapped a 1-cell and treated anything else as a failure,
        # while ALL THREE migrators it arms return more than one body, so every
        # body after the first would have been dropped and its `time_reference_1`
        # left pointing outside the batch -- an orphan, in a digest that prints
        # no orphan counter.
        #
        # `arming_vacuous` LEADS, for the reason `metadata_fold_vacuous` does:
        # a batch with nothing to arm and a batch where the arming carried
        # everything both render all-zero, and only this row tells them apart.
        #
        # THE FIVE `dropped_*` REASONS SUM TO `arming_bodies_dropped`, and
        # offered = carried + dropped. Printing the split rather than the total
        # is the point: "a body was dropped" is not actionable, "a body was
        # dropped because its class does not declare epoch_id" names the schema
        # increment that would fix it.
        ("arming_vacuous", "arming: NOTHING TO ARM in this batch"),
        ("arming_calls", "arming: calls made"),
        ("arming_bodies_offered", "  bodies OFFERED (denominator)"),
        ("arming_bodies_carried", "  bodies carried into the batch"),
        ("arming_bodies_dropped", "  bodies DROPPED"),
        ("arming_bodies_dropped_declined", "    dropped: migrator declined"),
        ("arming_bodies_dropped_id_not_preserved",
         "    dropped: primary did not preserve base.id"),
        ("arming_bodies_dropped_undeclared_edge",
         "    dropped: class does not declare epoch_id"),
        ("arming_bodies_dropped_not_rebuilt", "    dropped: rebuild failed"),
        ("arming_bodies_dropped_epoch_lost", "    dropped: epoch edge lost"),
        ("arming_extra_bodies_offered", "  of those, EXTRA bodies offered"),
        ("arming_extra_bodies_carried", "  of those, EXTRA bodies carried"),
        ("arming_calls_returning_multiple", "  calls returning more than one body"),
        # THE 1 -> N WITNESS. 1 today, because no class the arming reaches
        # declares `epoch_id` yet; the day one does, this moves and the rebuild
        # is exercised on real data for the first time. A 1 here is NOT proof
        # the rebuild works -- it is proof it has not been needed.
        ("arming_max_bodies_per_call", "  MAX bodies returned by one call"),
        # #60 OPTION A -- the epoch's own extents. VACUITY LEADS, for the same
        # reason `arming_vacuous` and `metadata_fold_vacuous` do: a batch with
        # no acquisition_epoch documents makes every number under it a zero
        # over a zero denominator, and a run that did nothing must not read
        # like a run that did everything.
        ("epoch_extent_vacuous", "epoch extents: NO acquisition_epoch IN THIS BATCH"),
        ("epoch_extent_sources_seen", "epoch extents: acquisition_epoch seen (denominator)"),
        ("epoch_extent_clocks_read", "  clock entries read"),
        ("epoch_extent_references_emitted", "  relative_references emitted"),
        ("epoch_extent_epochs_given_extent", "  epochs given an extent"),
        ("epoch_extent_references_lost",
         "  references LOST in the re-fold -- the epoch edge would dangle"),
        # THE REFUSALS, each its own row. Rolling them into one total would
        # reproduce the defect this pass's own header describes: "nobody looked"
        # and "looked and found nothing" are different facts.
        ("epoch_extent_refused_no_epoch_string", "  REFUSED: no epoch string"),
        ("epoch_extent_refused_no_clocks", "  REFUSED: no clocks block"),
        ("epoch_extent_refused_no_epoch_document", "  REFUSED: no epoch document"),
        ("epoch_extent_refused_no_session_document",
         "  REFUSED: no session document to anchor to"),
        ("epoch_extent_skipped_no_time", "  SKIPPED: no times => no reference"),
        # DUPLICATE and CONFLICTING are counted apart on purpose. A repeated
        # clock is expected (many acquisition_epoch documents share one epoch);
        # a repeat that DISAGREES about t0/t1 is a data fact worth seeing, and
        # summing the two would hide it inside the ordinary case.
        ("epoch_extent_duplicate_clock", "  duplicate clock dropped (expected)"),
        ("epoch_extent_conflicting_clock",
         "  CONFLICTING clock dropped -- two sources disagree on t0/t1"),
        # [dev_global_time unit is measured] (Jess Haley, 2026-12-02): on the
        # time model's schema only (0 on did-schema main today)
        ("epoch_extent_dev_global_time_carried",
         "  dev_global_time clock: source CARRIED as v1 (time-model schema only)"),
        # [device clocks on one epoch] (Jess Haley, 2026-10-26): each extent's
        # referent is its acquisition system; one that cannot be tied to
        # exactly one system is carried, as is the second of two disagreeing
        # sources (resolveEpochProbemap keeps those acquisition_epochs).
        ("epoch_extent_refused_no_system",
         "  not tied to exactly one acquisition system (sources)"),
        # [a rig's clock belongs to its device] (Jess Haley 2026-11-19): a tied
        # extent's referent is the rig's device entity (clocks, not references);
        # no fallback to the acquisition_system ([unnamed rig is malformed],
        # Jess Haley 2026-11-26): a system naming no device is refused, carried
        ("epoch_extent_referent_device",
         "  tied clocks whose referent is the rig's DEVICE entity"),
        ("epoch_extent_refused_no_device",
         "  tied to a system that names no device (sources, carried)"),
        # [untied epochs keep the session anchor] (Jess Haley, 2026-10-26): an
        # epoch whose extents all come from ONE untied source and agree keeps
        # a session-anchored reference; several sources or disagreeing ones
        # are carried (counted in epoch_extent_carried_sources below).
        # [agreeing untied sources count as one] (Jess Haley, 2026-11-12):
        # several untied sources stating the same clocks in the same order
        # with identical t0/t1 are anchored too. untied_epochs is the
        # denominator: anchored + epochs_carried equals it.
        ("epoch_extent_untied_epochs",
         "  epochs holding an untied source (denominator of the two below)"),
        ("epoch_extent_untied_session_anchored",
         "  of those, epochs kept on the SESSION anchor (sources agreeing)"),
        ("epoch_extent_untied_several_sources_anchored",
         "    of those, from SEVERAL agreeing sources"),
        ("epoch_extent_untied_epochs_carried",
         "  of those, epochs whose untied sources are CARRIED"),
        ("epoch_extent_carried_sources",
         "  acquisition_epoch sources CARRIED (untied or conflicting)"),
        ("arming_edge_declaration_unchecked",
         "  bodies whose edge declaration COULD NOT be consulted"),
        ("metadata_refused_unsafe_output", "  metadata fold: refused, unsafe output"),
        # The stimulus-response fold's sibling, rendered HERE beside it rather
        # than in that fold's own block above, because both count the SAME two
        # armingIsSafe refusals (`id_not_preserved`, `undeclared_edge`) and a
        # reader comparing them wants them adjacent. For this fold the second
        # one is EXPECTED on the guard arms: a declined stimulus_response_scalar
        # returns its stamped pre-body, whose class does not declare `epoch_id`,
        # so the refusal fires and the document keeps today's passthrough.
        ("response_refused_unsafe_output", "  response fold: refused, unsafe output"),
        # NOT an arming counter: reachable only when `mint_quarantined` > 0
        # (already a gate failure), and left un-repaired deliberately because
        # changing it would change a current result. Printed so the pre-existing
        # path is a number rather than a comment.
        ("method_parameters_epoch_not_in_batch",
         "method_parameters: epoch edge to a document NOT in the batch"),
        # THE PYRAVIEW FOLD (did-schema #88 port, 2026-10-21): a pyraview body
        # carrying only an epoch STRING passes through until the epoch entity
        # exists; this pass then re-runs the migrator with the epoch_id edge
        # stamped. Same reading as the two folds above.
        ("pyraview_seen", "pyraview seen"),
        ("pyraview_folds_emitted", "FOLDED (pyraview with its epoch edge)"),
        ("pyraview_folds_withheld", "  WITHHELD (fold did not validate)"),
        ("pyraview_refused_no_epoch_string", "  pyraview: no epoch string"),
        ("pyraview_refused_no_epoch_document", "  pyraview: no epoch document for the pair"),
        ("pyraview_refused_migrator_declined", "  pyraview: migrator declined"),
        ("pyraview_refused_unsafe_output", "  pyraview: refused, unsafe output"),
        # #88: a pyraview cannot pass through pass 1 (its tombstone lacks the v1
        # epochclocktimes block), so it DEFERS into the quarantine and is folded
        # here; an unresolved deferral stays quarantined and fails the integrity check loudly.
        ("pyraview_deferred_seen", "pyraview DEFERRED from pass 1 (in the quarantine)"),
        ("pyraview_deferred_resolved", "  deferred pyraview FOLDED (left the quarantine)"),
        ("pyraview_deferred_unresolved", "  deferred pyraview UNRESOLVED (stays quarantined)"),
        ("pyraview_deferred_epochs_minted", "  epochs minted for a deferred pyraview (it alone named them)"),
        # [every epoch clock time names its system's device] (T7, Jess Haley,
        # 2026-12-03), the time model only (0 on today's schema)
        ("pyraview_times_owned", "  deferred pyraview epoch times found to be one device's time"),
        ("epoch_lift_times_owned", "ingested-lift epoch times given their system's device"),
        ("spikewaves_deferred_seen", "spikewaves DEFERRED from pass 1 (in the quarantine)"),
        ("spikewaves_deferred_resolved", "  deferred spikewaves MIGRATED (left the quarantine)"),
        ("spikewaves_deferred_unresolved", "  deferred spikewaves UNRESOLVED (stays quarantined)"),
        ("spikewaves_deferred_quarantined", "  deferred spikewaves QUARANTINED by the re-run"),
        ("spikewaves_deferred_carried_dependent", "  deferred spikewaves CARRIED: an edge to a carried document"),
        ("spikewaves_deferred_epochs_minted", "  epochs minted for a deferred spikewaves (it alone named them)"),
        # [parked epochid is a link, not a term] (Jess Haley, 2026-12-01)
        ("methods_deferred_seen", "settings documents DEFERRED from pass 1 for their epoch"),
        ("methods_deferred_resolved", "  deferred settings MIGRATED with their epoch link"),
        ("methods_deferred_carried_unresolved", "  deferred settings CARRIED: the epoch is not resolved (carry-185)"),
        ("methods_deferred_quarantined", "  deferred settings QUARANTINED by the re-run"),
        ("methods_deferred_epochs_minted", "  epochs minted for a deferred settings document (it alone named them)"),
    ]),
    # #66 INCREMENT 1 (jess/2026-08-21): decompose an ingested epoch's serialized
    # `epochprobemap` into one epoch-scoped `<modality>_observation` per probe
    # row, retiring #30's coarse session-scoped observation for that same probe.
    #
    # READ `epochfiles_ingested_seen` FIRST -- it is the denominator and it is
    # ROUTINELY 0: only PRED, Dab and Soph carry ingested epochs, so three of six
    # corpora produce an all-zero block that says nothing about whether the fold
    # works. `probe_rows_total` is the FAN-OUT denominator (1 ingested doc -> N
    # probe rows); `observations_emitted` is the fan-out (and can EXCEED
    # probe_rows_total, because a `patch`/`sharp` row yields two observations).
    #
    # THE ROW PARTITION HOLDS BY CONSTRUCTION and is the cheapest defect check:
    #     probe_rows_total == (rows that emitted) + rows_no_subjectstring
    #                       + refused_no_subject + rows_unresolved_modality
    #                       + rows_image_deferred + rows_stimulator
    # Each row takes exactly one of those exits, so a violation is a counter that
    # stopped moving, not a corpus fact. (rows-that-emitted is not its own
    # counter; observations_emitted / numel(entries) recovers it when no
    # patch/sharp rows are present, which is the common case.)
    #
    # `session30_observations_retired 0` beside a non-zero `observations_emitted`
    # is "replacements landed, no #30 obs matched (or the match was the ambiguous
    # patch/sharp case)", NOT "nothing to do". `retire_skipped_ambiguous` and
    # `retire_no_match` are what separate those readings, so they are printed.
    ("epoch_probemap_fold", "did2.convert.resolveEpochProbemap", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("epochfiles_ingested_seen", "epochfiles_ingested seen  <- THE DENOMINATOR"),
        ("refused_no_epoch", "  REFUSED: no minted epoch document for this epoch"),
        ("probe_rows_total", "probe rows total  <- THE FAN-OUT DENOMINATOR"),
        ("rows_no_subjectstring", "  rows with an empty subjectstring column"),
        ("refused_no_subject", "  rows whose subjectstring resolved to no subject"),
        ("rows_unresolved_modality", "  rows with an unresolved modality (Guard A)"),
        ("rows_image_deferred", "  imaging rows DEFERRED (image cell not emittable in inc 1)"),
        ("rows_stimulator", "  rows whose type is a stimulator (the other direction)"),
        ("observations_emitted", "OBSERVATIONS emitted (>= rows: patch/sharp yield 2)"),
        ("mode_methods_written", "  observations built with a decided mode method term (resolveEpochProbemap recordingModeMethod)"),
        ("manipulations_emitted", "MANIPULATIONS emitted (stimulator rows that carry something the wiring and element do not)"),
        ("stimulator_manipulations_not_written", "  stimulator rows held by their wiring and element: no manipulation written"),
        ("stimulator_manipulations_kept_no_wiring", "  manipulation kept: the row has no wiring relation"),
        ("stimulator_manipulations_kept_other_subject", "  manipulation kept: the row names another subject than its element's"),
        ("stimulator_manipulations_not_written_row_carried", "  no manipulation: the row's v1 epochfiles_ingested is carried whole and holds it"),
        ("stimulator_manipulations_withheld_manifest_kept", "  manipulation withheld: the row's v1 document is kept whole (a file on no surviving body), so it holds the row"),
        ("instrument_resolved", "  with an instrument_id edge (probe resolved)"),
        ("instrument_omitted", "  instrument_id OMITTED (probe unresolved; edge optional)"),
        # device half (increment 2): the devicestring -> acq system + channels.
        ("device_strings_seen", "device strings seen (rows reaching the device half)"),
        ("device_acqsystem_resolved", "  device name RESOLVED to an acquisition_system"),
        ("device_acqsystem_unresolved", "  device name UNRESOLVED (edge omitted, not empty)"),
        ("device_channels_parsed", "  channel spec parsed cleanly"),
        ("device_channels_unparsable", "  channel spec had an unparsable group (partial)"),
        ("epoch_anchors_minted", "epoch 'during' anchors minted (one per epoch)"),
        ("session30_observations_retired", "#30 observations RETIRED (replaced)"),
        ("session30_anchors_removed", "  #30 session anchors removed (now unreferenced)"),
        ("retire_skipped_ambiguous", "  retire SKIPPED: >1 #30 obs of the same triple"),
        ("retire_no_match", "  no #30 obs matched the probe's (subject, instrument, class)"),
        # [ingested epochs keep their source files] (Jess Haley, 2026-12-29): no
        # ingestion_manifest is written; an epochfiles_ingested whose rows all have
        # a home retires once its original files are by-location bodies of its epoch.
        ("manifests_renamed", "ingestion_manifests written (0 since 2026-12-29: none is written)"),
        ("epochfiles_retire_candidates", "epochfiles_ingested whose every probe-map row has a home (retire candidates)"),
        ("epochfiles_retired", "  RETIRED: every original file on a surviving by-location body of its epoch"),
        ("retire_kept_files_not_carried", "  kept whole: an original file is on no surviving body (carry-190)"),
        ("retire_kept_nothing_made", "  kept whole: no file listed and no statement of its rows survives (carry-190)"),
        ("source_files_inspected", "original files of ingested epochs inspected ([ingested epochs keep their source files])"),
        ("ingested_epochs_source_files", "  ingested epochs given by-location bodies of their original files"),
        ("ingested_source_file_bodies", "  by-location bodies of ingested epochs' original files made"),
        ("source_file_bodies_by_presentation", "    of these, owned by the epoch's stimulus presentation"),
        ("source_file_bodies_role_recorded", "    placed under a recorded-signals rig file kind"),
        ("source_file_bodies_role_probe_map", "    placed under a probe-map rig file kind"),
        ("source_file_bodies_role_other", "    placed under a rig file kind of another role"),
        ("source_file_bodies_role_not_placed", "    placed under no single rig file kind (extension guess)"),
        ("rename_skipped_no_filenavigator", "  rename SKIPPED: no filenavigator_id (tombstone kept)"),
        ("rename_skipped_no_epoch", "  rename SKIPPED: no resolved epoch (tombstone kept)"),
        ("rename_quarantined", "  manifest QUARANTINED (0 since 2026-12-29: no manifest is written)"),
        # did-schema #88 (#73 item 39): no serialized probemap on the manifest,
        # so a document with ANY row that did not decompose keeps its tombstone.
        ("rename_skipped_rows_without_home", "  rename SKIPPED: a probemap row has no home (tombstone kept)"),
        ("rename_skipped_non_path_entry", "  not renamed: a file entry that is not a path ([manifest file list is file_paths]; carry-190)"),
        ("rename_skipped_no_rig_device", "  not renamed: no converted rig names its navigator, so no device to name ([clock alignment edge names] (2))"),
        ("manifest_entries_epochid", "file-list entries: the leading epochid:// entry"),
        ("manifest_entries_path", "file-list entries: paths"),
        ("manifest_entries_not_a_path", "file-list entries: NOT A PATH (refused, never dropped)"),
        ("epochfiles_kept_carry_noted", "  kept whole with a carried_as_v1 note citing carry-190 ([kept epoch-file documents cite carry rows])"),
        # [an epoch file kept for a malformed element is malformed] (Jess Haley, 2026-12-11)
        ("epochfiles_kept_malformed_noted", "  kept whole only for an element carried as malformed: note citing carry-170 and the element (malformed by dependency)"),
        # [probe wiring is a relation] (Jess Haley 2026-11-01): one `connected to`
        # directed_relation per (probe, rig, epoch, channels); replaces #73 item
        # 56's shared acquisition_channels document.
        ("wiring_relations_minted", "probe wiring relations minted (connected to, RO:0002170)"),
        # THE TIME MODEL (DID-matlab #484 W1, W2; Jess Haley 2026-12-02): wirings recorded
        # once for several epochs, the standing epoch groups and their memberships (0 today)
        ("wiring_relations_grouped", "  wiring relations timed by a standing epoch group"),
        ("wiring_epoch_groups_minted", "  epoch groups minted (one per rig setup held in 2+ epochs)"),
        ("wiring_group_memberships", "  member_of relations of epochs to their groups"),
        # [one epoch group per rig setup] (Jess Haley, 2026-12-27): a rig's
        # setup is the set of wirings it holds in an epoch; the setups are the
        # groups' denominator (a one-epoch setup makes no group)
        ("wiring_rig_setups", "  rig setups seen (session, rig, set of wirings)  <- GROUP DENOMINATOR"),
        # census counters (2026-12-30, report only): the setups' epochs
        ("wiring_setup_epochs", "    (session, rig, epoch) holdings of those setups (the v1 epochs)"),
        ("wiring_setups_multi_epoch", "    setups held in 2+ epochs (each one group)"),
        ("wiring_setup_epochs_shared", "    epochs held by those setups"),
        ("wiring_relations_per_setup", "  relations added for a wiring held across a rewiring (one per further setup)"),
        # [acquisition system is a device entity] (Jess Haley 2026-11-19,
        # did-schema did_v2_standing_wiring_plan.md): the wiring's parent is
        # the rig's device entity, the only parent ([unnamed rig is malformed],
        # Jess Haley 2026-11-26: no fallback to the acquisition_system).
        ("wiring_parent_device", "  of which wired to the rig's DEVICE entity"),
        ("rig_devices_indexed", "rig device entities indexed (acquisition_system.device_id)"),
        ("rows_unwirable", "  rows with channels but no probe or no rig to wire (v1 document kept)"),
        ("rows_unwirable_rig_no_device", "    of which the rig's system names no device"),
        ("wiring_types_interleaved", "  rows whose channel types interleave (v1 document kept)"),
        # [probe in several rows is one wiring] (Jess Haley 2026-11-03): a
        # probe listed in several rows is one statement and one relation per
        # system holding its rows' channels in row order.
        ("wiring_several_rows_merged", "  relations holding a probe's several rows' channels (one per probe, system, epoch)"),
        ("wiring_several_rows_folded", "  rows folded into an earlier row of the same probe and system"),
        ("wiring_several_rows_disagree", "  rows of a probe whose several rows disagree on type or subject (v1 document kept)"),
        # [clamp mode of unrecorded probe dropped] (Jess Haley 2026-11-03)
        ("mode_statements_seen", "`element type` statements of a shared device kind (patch, sharp, microscope)"),
        ("mode_statements_dropped_unrecorded", "  DROPPED: the probe never recorded (ingested session, no probe-map row names it)"),
        ("mode_statements_dropped_recorded", "  DROPPED: a recorded probe whose kind and recording modes rebuild the word ([recording mode terms])"),
        ("mode_statements_kept_session_not_ingested", "  kept: the session has no ingested epoch (NDI's second pass reads it)"),
        # Jess Haley 2026-11-30 [patch element type no longer built]: pass 1
        # builds no `element type` statement for a shared-kind probe of an
        # ingested session; this pass builds the ones it keeps.
        ("mode_statements_deferred_read", "`element type` statements pass 1 did not build (read here)"),
        ("mode_statements_built_kept", "  BUILT here, where kept"),
        ("mode_statements_build_quarantined", "  QUARANTINED when built here"),
        # Jess Haley 2026-11-30 [element type not rebuilt carries the element]:
        # where this pass would keep the statement, pass 1 carries the element
        # whole as v1 (carry-181); what this pass would still keep is
        # quarantined unbuilt. NaN: pass 1's count not in the result.
        ("elements_carried_type_not_ingested", "elements pass 1 CARRIED as v1 (carry-181): shared device kind, session has no ingested epoch"),
        ("elements_carried_type_not_rebuilt", "elements pass 1 CARRIED as v1 (carry-181): probe-map rows and kind do not rebuild the word"),
        ("mode_statements_quarantined_not_carried", "  QUARANTINED unbuilt: kept here although pass 1 did not carry the element"),
        ("channels_unbindable_type", "  rows whose channel type is not one of the ten channel types (no wiring)"),
        ("channels_derived_read_mode", "  channel groups naming a derived read mode (dep, den, dimp, ...; not a channel type)"),
        ("rigs_without_daqsystem", "  rigs a devicestring names with no daqsystem document (no system minted)"),
        ("fold_quarantined", "QUARANTINED by the fold (observations/anchors)"),
        # 2026-10-21 (Jess Haley, did-schema V_eta_recording_observation_plan.md):
        # each recording observation is `data_body` true and the epoch's files
        # are its opaque_bodies, shared through a repeated owner_id. BY LOCATION
        # means the file is NAMED, not checked: the test corpora carry document
        # JSON only, so "files named but absent" is a property of the test data.
        ("epochs_with_observations", "epochs with a surviving recording observation  <- BODY DENOMINATOR"),
        ("epochs_from_archive", "  epochs whose bodies are the ingested archive (as attached)"),
        ("epochs_by_location", "  epochs whose bodies are named files, by location"),
        ("epochs_no_file_named", "  epochs with NO file to point at (observation has no body)"),
        ("bodies_from_archive", "opaque_bodies from ingested archive series"),
        ("archive_members_carried", "  archive members carried as attached"),
        ("bodies_by_location", "opaque_bodies by location (files named, presence NOT checked)"),
        ("bodies_size_and_checksum_omitted", "  of which size + checksum omitted (no disk read in this pass)"),
        # [a file takes its rig file kind's format] (Jess Haley, 2026-12-27,
        # did-schema did_v2_go_forward_class_audit.md): each file by location
        # takes the format of the one rig file kind whose pattern matches it;
        # a file placed under no single kind keeps its extension guess and is
        # listed (epoch_file_kind_not_placed). The four rows below the first
        # sum to it.
        ("epoch_files_inspected", "epoch files by location inspected  <- FILE FORMAT DENOMINATOR"),
        ("epoch_files_format_of_kind", "  in the format of the one rig file kind matching it"),
        ("epoch_files_no_rig_kinds", "  its rig states no file kinds (extension guess, listed)"),
        ("epoch_files_no_kind_matched", "  no rig file kind matches it (extension guess, listed)"),
        ("epoch_files_several_kinds", "  several rig file kinds match it (extension guess, listed)"),
        ("body_owner_links", "  owner_id links (body x observation; shared bodies)"),
        # [non-specimen channel groups get their own owner] (Jess Haley
        # 2026-11-17, did-schema did_v2_go_forward_class_audit.md): a digital,
        # auxiliary or analog output group of an ingested archive is owned by
        # its own statement, not the recording observations. The three
        # series rows sum to the first; the four owner rows plus kept-recording
        # sum to the non-specimen row; the three entity rows sum to the four
        # owner rows.
        ("archive_series_seen", "ingested archive series carried  <- GROUP OWNER DENOMINATOR"),
        ("archive_series_specimen", "  analog input groups (ai): owned by the recording observations"),
        ("channel_groups_non_specimen", "  digital, auxiliary and analog output groups (di, do, ax, ao)"),
        ("archive_series_other", "  other series (channel_list.bin, time, events): owned by the recording observations"),
        ("group_owners_digital", "    owned by a `logical` observation (di, do)"),
        ("group_owners_auxiliary", "    owned by a voltage observation (ax)"),
        ("group_owners_analog_output_manipulations", "    owned by a manipulation of the subject by the wired device (ao)"),
        ("group_owners_analog_output_observations", "    owned by an observation of the acquisition system's output (ao)"),
        ("group_owner_kept_recording_no_device", "    kept on the recording observations: the system has no device entity"),
        ("group_owner_entity_wired_device", "      the one device wired to the group's channels: the entity (the instrument of an ao manipulation)"),
        ("group_owner_entity_acquisition_system_unwired", "      entity: the acquisition system's device (no device wired)"),
        ("group_owner_entity_acquisition_system_several_devices", "      entity: the acquisition system's device (several devices wired)"),
        ("group_owners_quarantined", "    group owners QUARANTINED (their bodies withheld, the archive kept)"),
        ("body_build_refused", "  epochs whose bodies could not be BUILT (see first error)"),
        ("bodies_quarantined", "  bodies QUARANTINED"),
        ("observes_retired", "`observes` relations retired (replaced by instrument_id)"),
        # 2026-10-21 (Jess Haley, "a"): a spike-sorted neuron's per-epoch
        # observation (time, data_body, its element_epoch .vhsb as the body).
        ("spike_epochs_seen", "spikes element_epochs seen  <- SPIKE DENOMINATOR"),
        ("spike_trains_emitted", "  spike-train observations emitted"),
        # 2026-11-30 (Jess Haley, [spike times share one variable, the
        # subject decides]): the trains by subject, and the probe-map
        # `spikes` rows' recordings with the same variable (GO:0001508)
        ("spike_trains_subject_unit", "    about a sorted unit (cell or Group)"),
        ("spike_trains_subject_other", "    about another entity (0 by construction)"),
        ("spike_time_recordings_emitted", "  probe-map spikes-row recordings (GO:0001508, about the row's subject)"),
        ("spike_instrument_resolved", "    with the sorted-from instrument resolved"),
        ("spike_bodies", "  spike-train bodies (epoch_binary_data.vhsb)"),
        ("spike_bodies_quarantined", "  spike-train bodies QUARANTINED"),
        ("spike_refused_no_epoch", "  refused: no epoch document"),
        ("spike_epochs_no_file", "  refused: no epoch_binary_data.vhsb named"),
        # 2026-10-22 (Jess Haley, F1 [epoch dissolution before merge]): every
        # acquisition_epoch (v1 element_epoch) dissolves into its per-epoch
        # observation + own anchor + body, keyed on the element type; the
        # kept rows say why one did not. TARGET: kept rows 0.
        ("acquisition_epoch_seen", "acquisition_epoch seen  <- DISSOLUTION DENOMINATOR"),
        ("acquisition_epoch_dissolved", "  DISSOLVED (observation + own anchor + body, id kept)"),
        ("element_epoch_anchors_minted", "  per-train epoch anchors minted"),
        ("element_epoch_anchors_owner_from_extent", "    of which the device extent's time (time-model schema only)"),
        ("acquisition_epoch_kept_type_undecided", "  KEPT: element type has no decided row"),
        ("acquisition_epoch_kept_types", "    kept, by element type"),
        ("acquisition_epoch_kept_no_epoch", "  KEPT: no epoch document"),
        ("acquisition_epoch_kept_no_file", "  KEPT: no epoch_binary_data.vhsb named"),
        ("acquisition_epoch_kept_clock", "  KEPT: not exactly one dev_local_time clock"),
        ("acquisition_epoch_kept_not_rebuilt", "  KEPT: observation, anchor or body did not validate"),
        ("acquisition_epoch_kept_ensemble_unverified", "  KEPT: ensemble combined bytes, members' trains not verified"),
        ("acquisition_epoch_kept_extent_carried", "  KEPT: its extent is carried (epochMint could not tie it to one system)"),
        # 2026-10-21 (Jess Haley, "a"): a v1 daqreader_*_epochdata_ingested is
        # retired only when every file it holds has a new per-epoch owner.
        ("archive_docs_inspected", "v1 ingested archives inspected  <- ARCHIVE DENOMINATOR"),
        ("archive_docs_retired", "  retired (every file owned by a new data body)"),
        ("archive_docs_kept_unowned_files", "  KEPT: a file with no new owner"),
        ("archive_files_unowned", "    files with no new owner"),
        ("archive_kept_referenced", "  KEPT: still referenced by a survivor"),
        ("archive_dangling_references", "    dangling references found (and avoided)"),
        ("archives_kept_carry_noted", "  kept whole with a carried_as_v1 note citing carry-191 ([kept epoch-file documents cite carry rows])"),
        ("archive_kept_clock_not_carried", "  KEPT: a clock it states is on no emitted time reference"),
        # [stimulus log owned by its presentation] (Jess Haley 2026-11-19): a
        # stimulus system's archive (channel_list.bin + evmktx, no recording
        # owner) -> bodies of the epoch's presentation; the archive then
        # retires as above. With no presentation it is carried as v1, carry-222
        # ([an unmatched stimulus log is carried as v1], Jess Haley 2026-12-26,
        # replacing [stimulus log fallback is a manipulation]).
        ("stimulus_log_archives_seen", "stimulus-log archives (no recording owner)  <- STIMULUS LOG DENOMINATOR"),
        ("stimulus_log_to_presentation", "  owned by the epoch's stimulus presentation"),
        ("stimulus_log_kept_several_presentations", "  KEPT: several presentations match"),
        ("stimulus_log_kept_no_epoch", "  KEPT: no epoch entity"),
        ("stimulus_log_kept_no_system", "  KEPT: not exactly one acquisition system for its reader"),
        ("stimulus_log_kept_clock", "  KEPT: a clock reference not built"),
        ("stimulus_log_kept_no_presentation", "  KEPT: no presentation, carried as v1 citing carry-222 ([an unmatched stimulus log is carried as v1])"),
        ("stimulus_log_kept_not_built", "  KEPT: its bodies could not be built"),
        ("stimulus_log_quarantined", "  documents QUARANTINED"),
        ("stimulus_log_bodies", "  log bodies emitted"),
        ("stimulus_log_clock_references_emitted", "  clock references emitted for the logs"),
        # [clock only on the time reference] (Jess Haley 2026-11-01): the
        # archive's epochtable -> one relative_time_reference per clock onto the
        # epoch, named by the epoch's recording observations.
        ("epoch_clock_archives_read", "v1 ingested archive epochtables read  <- EPOCH CLOCK DENOMINATOR"),
        ("epoch_clocks_stated", "  clocks stated"),
        ("epoch_clocks_no_time", "    no times (no_time or non-finite: nothing to carry)"),
        ("epoch_clocks_refused", "    REFUSED: stated with times, no reference built (archive kept)"),
        ("epoch_clock_references_minted", "  clock time references minted"),
        ("epoch_clock_references_emitted", "  clock time references emitted (named by a surviving observation)"),
        ("observations_withheld_clock", "  observations WITHHELD: a clock reference they name did not validate"),
        # #73 review item 61: a v1 daqmetadatareader_epochdata_ingested's data.bin
        # becomes an opaque_body owned by the epoch's stimulator manipulation(s).
        ("metadata_archives_inspected", "v1 metadata archives inspected  <- METADATA ARCHIVE DENOMINATOR"),
        ("metadata_archives_carried_for_ndi", "  carried as v1 for NDI's second pass ([ingested stimulus file is a body of the presentation])"),
        # 2026-10-21 (Jess Haley, "a"): pyraview levels owned by the epoch's
        # recording observation; the separate observation is retired.
        ("pyraview_observations_seen", "pyraview observations seen  <- PYRAVIEW DENOMINATOR"),
        ("pyraview_observations_retired", "  retired (levels moved to the recording observation)"),
        ("pyraview_levels_repointed", "  level bodies re-pointed"),
        ("pyraview_kept_no_recording_observation", "  KEPT: no recording observation for element+epoch"),
        ("pyraview_kept_referenced", "  KEPT: still referenced by a survivor"),
        ("pyraview_repoint_quarantined", "  re-point QUARANTINED (kept as it was)"),
        # [pyraview leftovers, schema form] (Jess Haley, 2026-10-21): the data
        # type onto the recording observation's value; the anchor dropped when
        # it equals the epoch, else its start is the levels' time key origin.
        ("pyraview_data_type_moved", "  data type placed on the recording observation's value"),
        ("pyraview_kept_data_type_conflict", "  KEPT: data type differs from one already placed"),
        ("pyraview_anchor_equal_epoch_dropped", "  anchor equal to the epoch: dropped"),
        ("pyraview_anchor_to_time_key", "  anchor differs from the epoch: start carried by the time key"),
        ("pyraview_anchor_not_comparable_to_time_key", "  anchor NOT COMPARABLE (epoch states no extent): start carried by the time key"),
        ("pyraview_kept_start_conflict", "  KEPT: anchor start is not the levels' time origin"),
        # [sorter input] (Jess Haley, 2026-10-21): a sorter calculation's
        # input is its electrode's per-epoch recording observations, else
        # the electrode entity (its entity_id; no input_id).
        ("sorter_calculations_seen", "sorter calculations seen  <- SORTER DENOMINATOR"),
        ("sorter_inputs_linked", "  input_id to the electrode's recording observations"),
        ("sorter_input_edges", "    input_id edges added"),
        ("sorter_input_fallback_entity", "  FALLBACK: no recording observation, the electrode entity"),
        ("sorter_link_quarantined", "  link QUARANTINED (kept as it was)"),
        ("spike_calculations_seen", "spikewaves calculations (spike times, waveforms)"),
        ("spike_calculations_linked", "  linked to the element's recording observation of their epoch"),
        ("spike_calculation_input_edges", "  input_id edges added"),
        ("spike_calculation_input_fallback", "  FALLBACK: no recording observation of that element and epoch"),
        ("spike_calculation_link_quarantined", "  link QUARANTINED (kept as it was)"),
        # the baths epochMint left waiting for the epoch times this pass
        # mints from the ingested archives (waitingBaths)
        ("epoch_clock_references_named_by_waiting_baths", "epoch clock references kept for a waiting bath (no observation names them)"),
        ("waiting_baths_seen", "waiting baths from epochMint  <- denominator"),
        ("waiting_baths_on_epoch_time", "  re-pointed at the epoch's time on its clock"),
        ("waiting_baths_carried_no_epoch_time", "  CARRIED (carry-157): the epoch has no one time on its clock"),
        ("waiting_baths_refused_invalid", "  refused: re-pointed bath did not validate"),
        ("waiting_bath_region_parts_kept", "  carried baths' region parts kept: another document names them"),
        ("waiting_bath_region_parts_dropped", "  carried baths' region parts dropped with the bath"),
    ]),
    # #61's RESOLVER HALF (TEAM-SIGN-OFF [stimulus response] 2026-08-08): the
    # run knobs move inline onto the calculation whose value kind is
    # harmonic_component (did-schema #88: `interaction.method`), and `method_id`
    # is dropped, because the schema says a statement carries the inline method
    # OR the edge, never both.
    #
    # READ `leaves_seen` AND `suppressed_responses_seen` AS A PAIR, ALWAYS.
    # `leaves_seen: 0` alone is ambiguous and the pass was built so that it does
    # not have to be:
    #     0 leaves, 0 suppressed   this corpus has no stimulus responses.
    #     0 leaves, N suppressed   BLOCKED UPSTREAM. +migrators_j/
    #                              stimulus_response_scalar.m's epoch gate
    #                              suppresses the fold whenever the v1 body has
    #                              an `element_epochid` string and jEpochDocId
    #                              answers '' -- which is every did_v1 document
    #                              by construction -- so pass 1 emits no leaf at
    #                              all until #60 stamps the epoch_id edge. This
    #                              is the EXPECTED reading today.
    #     N leaves, 0 inlined      a real defect in resolveResponseParameters,
    #                              unless refused_total accounts for all of them.
    #
    # IT DELETES NOTHING, BECAUSE NOTHING IS LEFT TO DELETE. Since Jess Haley's
    # [response parameters as a shared method] (2026-10-21) each parameters
    # document is CONVERTED IN PLACE into a standalone `method` document, id
    # preserved, and the responses keep their `method_id` edge to it. The
    # `parameters_documents_*` rows are no longer a verify-before-delete gate:
    # referenced/unreferenced is evidence about SHARING (how many methods some
    # response uses), and `_deleted` must stay 0.
    ("response_parameters_fold", "did2.convert.resolveResponseParameters", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("leaves_seen", "harmonic_component calculations  <- DENOMINATOR"),
        ("leaves_with_edge", "  carrying method_id"),
        ("leaves_without_edge", "  no such edge (complete as they stand)"),
        ("suppressed_responses_seen", "v1 responses STILL SUPPRESSED by the epoch gate"),
        ("parameters_documents_seen", "parameters documents  <- CONVERSION DENOMINATOR"),
        # Jess Haley 2026-10-21 ("b"): one standalone `method` per parameters
        # document, id preserved; the responses keep `method_id` (was INLINED).
        ("methods_minted", "METHOD DOCUMENTS MINTED (one per parameters document)"),
        ("leaves_already_on_method", "  responses already pointing at a method document"),
        # A FIELD-VALUE count, not a document count: one leaf contributes up to
        # five. It must not be read down the same column as `methods_minted`.
        ("fields_copied", "  field VALUES copied (cells, not documents)"),
        # did-schema #88: an entry holds exactly one value form, so a knob the
        # writer left [] cannot be stated. Counted here so it does not vanish.
        ("knobs_empty_not_stated", "  writer-empty knobs NOT stated (no value form)"),
        # Jess Haley 2026-10-21 ("c"): [] given NDI's documented meaning
        # (prestimulus_normalization -> 0, prestimulus_time -> left out).
        ("knobs_empty_ndi_defined", "  writer-empty knobs given NDI's defined meaning"),
        ("harmonic_checked", "freq_response cross-checked against value.harmonic"),
        ("harmonic_uncheckable", "  not checkable (one side unreadable)"),
        ("refused_total", "REFUSED (total)"),
        ("refused_not_in_batch", "  referent not in this batch"),
        ("refused_ambiguous", "  two documents claim that id"),
        ("refused_wrong_class", "  referent is the wrong class"),
        ("refused_no_fields", "  none of the five knobs present"),
        ("refused_inline_present", "  the leaf already carries inline parameters"),
        ("refused_harmonic_mismatch", "  freq_response ~= value.harmonic"),
        # Jess Haley 2026-10-27 [parameter names map by table]: a setting the
        # name table (did2.convert.tuningNames) does not hold keeps the
        # parameters document v1.
        ("refused_unknown_setting", "  a setting the name table does not hold"),
        ("fold_quarantined", "QUARANTINED by the fold"),
        ("parameters_documents_referenced_after", "SHARING: method documents some response uses"),
        ("parameters_documents_unreferenced_after", "  used by no response (evidence only)"),
        # 0 by construction -- each parameters document is converted in place
        # into a method document (id preserved), so nothing is removed. Printed
        # anyway: a non-zero would mean documents vanished from the batch.
        ("parameters_documents_deleted", "parameters documents DELETED (0 by construction: converted in place)"),
        # Jess Haley 2026-11-12 [response computed from the spike times]: each
        # response lists its unit's spike-times observation for its epoch as
        # an input; one with none is listed in the migration report. isspike
        # is then not written (rebuilt from the input); one that disagrees
        # keeps the parameters document v1.
        ("spike_observations_seen", "spike-times observations in the batch"),
        ("spike_input_linked", "responses GIVEN their spike-times input"),
        ("spike_input_already_linked", "  already had it (a re-run)"),
        ("spike_input_not_found", "  NO matching spike-times observation (listed in the report)"),
        ("spike_input_ambiguous", "  two or more matching (not guessed; listed)"),
        ("spike_input_link_quarantined", "  link did not validate (kept without it)"),
        ("isspike_rebuilt_from_inputs", "methods with isspike NOT written (rebuilt from inputs)"),
        # Jess Haley 2026-11-30 [isspike no longer built]: no isspike
        # parameter is built; a parameters document no converted response
        # uses that states isspike keeps it v1.
        ("refused_isspike_no_converted_user", "  REFUSED: states isspike, no converted user (kept v1)"),
        ("refused_isspike_disagrees", "  REFUSED: isspike disagrees with the inputs (kept v1)"),
        # Jess Haley 2026-11-12 [orphaned response settings are an accepted
        # loss]: a parameters document nothing refers to, with an identical
        # used twin in its session, is not migrated (listed in the report's
        # known_v1_defects); one with no such twin is converted as before.
        ("orphans_seen", "parameters documents nothing refers to (orphans)"),
        ("orphans_dropped_identical_twin", "  NOT MIGRATED: identical used twin (accepted loss, listed)"),
        ("orphans_kept_no_identical_twin", "  no identical used twin: converted as before"),
        # [mean+F1 is derived from mean and F1] (Jess Haley, 2026-12-01,
        # did-schema#437): a 'mean+F1' response, derived from its mean and F1
        # inputs, is not a leaf of this pass (no spike input, not a user in
        # its parameters document's checks)
        ("derived_responses_seen", "derived responses ('mean+F1'): not leaves, no spike input"),
    ]),
    # TEAM DECISION 2026-08-11: generic_file -> opaque_body + a statement whose
    # `variable` comes from the sibling ontologyLabel.
    #
    # READ `generic_files_seen` BEFORE ANYTHING ELSE ON THIS BLOCK. All six
    # corpora held ZERO `generic_file` documents at run 31327383671, so an
    # all-zero block is the EXPECTED output and says nothing whatever about
    # whether the fold works -- the class is written by the Babu converter, for
    # datasets that are not in this gate. The corpora are a SAMPLE. A non-zero
    # `generic_files_seen` is the first line that carries information; the
    # refusal breakdown under it then says why anything did not fold.
    # Jess Haley 2026-12-11 [an image's label is its variable] and 2026-12-12
    # [labelled masks migrate; maps wait for the dataset map]: an image's v1
    # ontologyLabel is consumed where its image migrated with the label as its
    # variable; a map's label, and the label of a carried image, are kept.
    # READ `image_labels_seen` FIRST: a corpus with no image labels reads all
    # zero below it, which says nothing about the pass.
    ("image_label_consumption", "did2.convert.consumeImageLabels", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("labels_seen", "ontologyLabel documents"),
        ("not_an_image_label", "  not an image label (not touched)"),
        ("image_labels_seen", "  image labels"),
        ("consumed", "CONSUMED: the image took the label as its variable"),
        ("kept_map", "  KEPT: a closest identifier map's label (waits for the dataset map)"),
        ("kept_target_carried", "  KEPT: its image is carried as v1"),
        ("kept_target_absent", "  KEPT: its image is not in the batch"),
        ("kept_variable_differs", "  KEPT: its image's variable is not the label's"),
        ("migrated_before", "batch before"),
        ("migrated_after", "batch after"),
    ]),
    ("generic_file_fold", "did2.convert.foldGenericFiles", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("generic_files_seen", "generic_file documents"),
        ("ontology_labels_seen", "ontology_label documents"),
        ("labels_pointing_at_a_file", "  of those, labelling a generic_file"),
        ("files_folded", "FOLDED to term_observation + opaque_body"),
        ("refused_total", "REFUSED (total)"),
        ("refused_no_label", "  no sibling ontologyLabel"),
        ("refused_ambiguous_label", "  two labels on one file"),
        ("refused_label_node_empty", "  label carries no ontologyNode"),
        ("refused_no_document_id", "  no document_id edge"),
        ("refused_referent_not_in_batch", "  referent not in this batch"),
        # [generic stage is lossless] (Jess Haley, 2026-10-25): a file whose
        # date_created/date_updated have no home in the data_body model is no
        # longer folded with the dates dropped; it is refused and carried as v1.
        ("refused_unplaced_dates", "  dates have no home: CARRIED AS v1"),
        # [generic file with no format needs mapping] (Jess Haley, 2026-11-30):
        # an empty formatOntology is carried as v1 (carry-179)
        ("refused_no_format", "  no formatOntology: CARRIED AS v1 (carry-179)"),
        # pass 1 carried it as v1 (carry-100, carry-064): never folded
        ("refused_carried_as_v1", "  carried as v1 by pass 1: not folded"),
        ("fold_quarantined", "QUARANTINED by the fold"),
        # 0 by construction -- this pass writes to no ontology_label. Printed
        # because `ontology_label` is a ~7,007-document passthrough class and a
        # silent change to it would be ten times the size of the fold.
        ("labels_deleted", "ontology_label documents deleted"),
        ("labels_modified", "ontology_label documents modified"),
        # THE UNHELD HALF (Jess, 2026-10-14, lightsheet point 3): a
        # fileReference named by a lightsheet pyramid's carried
        # `source_file_id` becomes that observation's unheld opaque_body.
        # READ `store_carriers_seen` FIRST: no corpus in the gate holds a
        # lightsheet pyramid, so all-zero here is the EXPECTED reading.
        ("store_records_seen", "file_reference documents"),
        ("store_carriers_seen", "observations carrying source_file_id"),
        ("stores_folded", "FOLDED to an unheld opaque_body (id kept)"),
        ("stores_folded_ome_zarr", "  of those, an OME-Zarr store (format EMPTY:0000259)"),
        ("stores_folded_tiff_folder", "  of those, a SmartSPIM TIFF folder (format EDAM:format_3591)"),
        ("store_refused_total", "store records REFUSED (total)"),
        ("store_refused_not_in_batch", "  named record not in this batch"),
        ("store_refused_not_a_file_reference", "  named document is not a file_reference"),
        ("store_refused_shared", "  record named by two observations"),
        ("store_refused_no_original_path", "  record has no original_path"),
        ("store_carriers_stripped", "carriers stripped WITHOUT a fold (keys lost)"),
        ("store_fold_quarantined", "QUARANTINED by the store fold"),
        ("store_records_left_passthrough", "file_reference named by no observation (passthrough)"),
        ("store_records_carried_as_v1", "file_reference carried as v1 in pass 1 (never folded)"),
        ("store_skipped_carried_as_v1", "  carriers naming one: link kept, not folded"),
        ("store_checksums_to_report", "  .zattrs checksums carried in the migration report, not content_hash"),
        ("store_sizes_unrecorded", "  folded with file_size 0 (unrecorded: size_bytes left out)"),
        # Point 8: the pyramid's t unit and channel names onto its levels' keys.
        ("level_bodies_seen", "level sampled_bodies owned by a pyramid observation"),
        ("level_bodies_completed", "  completed from the pyramid (t unit / channel names)"),
        ("level_unit_disagreements", "  z/y/x unit DISAGREEMENTS with the pyramid (not overwritten)"),
        ("level_bodies_without_pyramid", "level sampled_bodies whose pyramid is not in the batch"),
        ("level_completion_quarantined", "QUARANTINED by the level completion"),
        # Point 10: units with no UO mapping stay name-only, counted.
        ("pyramid_key_units_name_only", "pyramid key units left NAME-ONLY (no UO mapping)"),
        # Point 1: "during the session" references minted for marked documents.
        ("session_references_marked", "documents marked for a session time reference"),
        ("session_references_minted", "  minted (relative_time_reference intervalDuring)"),
        ("observations_without_session", "  NO session document in the batch (left without one)"),
        ("session_references_ambiguous", "  two session documents claim the session id (refused)"),
        ("session_references_quarantined", "  minted but QUARANTINED"),
    ]),
    # DORMANT BY TEAM DECISION 2026-08-12. The pass RUNS and EMITS NOTHING.
    # The agreed model is ONE statement per source document holding an ARRAY of
    # booleans against a TIME AXIS, and the team chose to WAIT for `axes[]`
    # (DID-schema OPEN_WORK #45 -> #32) rather than ship the 1->N
    # one-statement-per-interval shape as an interim step.
    #
    # SO EXACTLY TWO ROWS BELOW ARE INFORMATIVE TODAY: `sources_seen` and
    # `intervals_seen` -- how much `valid_interval` data is waiting on that
    # build. `dormant` prints first among them. Every emission row is 0 BY
    # DECISION; every `refused_*` row is 0 because IT WAS NOT EVALUATED, which
    # is not the same as "nothing was refused". The rest of this note describes
    # the ARMED path and is kept for when it is re-armed.
    #
    # READ `sources_seen` BEFORE ANYTHING ELSE ON THIS BLOCK, and read it twice,
    # because zero means two different things here and only one of them is a
    # statement about the pass:
    #
    #   (a) as a SAMPLE fact -- all six corpora held ZERO `valid_interval`
    #       documents at run 31327383671, so an all-zero block says nothing
    #       whatever about whether the decompose works. markgarbage is an
    #       opt-in curation app; most datasets never ran it.
    #   (b) as HAZARD 1 LOOKING CORRECT -- because markgarbage is opt-in, NO
    #       document means the whole epoch is GOOD DATA (markgarbage.m:172-176
    #       returns the whole requested span on an empty record). A corpus with
    #       no sources MUST come out with `statements_emitted` 0. If that line
    #       is ever non-zero beside `sources_seen` 0, every epoch in every
    #       markgarbage-free dataset has just been reclassified, and NO OTHER
    #       INSTRUMENT HERE COULD SEE IT: quarantine and orphans are 0 either
    #       way.
    #
    # `sources_fully_decomposed` is a DELETION GATE, not a statistic: the
    # `valid_interval` tombstone may be retired only when it equals
    # `sources_seen` and `refused_total` is 0. `split_anchor_intervals` is a
    # PREDICTION UNDER TEST (CHANGE 5 measured that every markvalidinterval call
    # site passes one reference for both ends, so it should stay 0), and
    # `inheritance_candidates` is an OPEN TEAM QUESTION WITH A SIZE -- the
    # subjects NDI's `underlying_element` fallback serves, which nothing else in
    # this repo computes.
    ("valid_interval_decompose", "did2.convert.resolveValidIntervals", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("dormant", "DORMANT (1 = emits nothing by decision, 2026-08-12)"),
        ("sources_seen", "valid_interval documents (deferred work, waiting on axes[])"),
        ("epoch_documents_seen", "epoch documents to anchor to"),
        ("intervals_seen", "intervals seen"),
        ("intervals_decomposed", "DECOMPOSED (0 while dormant)"),
        ("statements_emitted", "logical_observation emitted (0 while dormant)"),
        ("references_emitted", "relative_reference emitted"),
        ("split_anchor_intervals", "split-anchor intervals (expect 0)"),
        # THE PROVENANCE HALF OF THIS REPORT, unrendered until 2026-08-11.
        # Neither pair is a refusal and neither is a loss: each records WHERE a
        # value came from, so "they agreed" and "we fell back" stay
        # distinguishable. The timeref's session id is the AUTHORITATIVE one --
        # it names the session the referent lives in -- and the document's
        # base.session_id is the fallback (resolveValidIntervals.m:725-734).
        ("anchor_session_from_timeref", "anchor session from the timeref (authoritative)"),
        ("anchor_session_from_document", "  fell back to base.session_id"),
        # The verb is a CONSTANT in both branches; what the branch records is
        # the EVIDENCE for calling it curation (resolveValidIntervals.m:893-928).
        ("method_from_app_block", "method: the source names a producer app"),
        ("method_from_class_default", "  no app block -> the class default"),
        ("sources_fully_decomposed", "DELETION GATE: sources fully decomposed"),
        ("sources_partly_decomposed", "  sources only partly decomposed"),
        ("refused_total", "REFUSED (total)"),
        ("refused_no_element_id", "  no element_id"),
        ("refused_no_intervals", "  no readable interval"),
        ("refused_no_anchor_block", "  entry carries no timeref block"),
        ("refused_no_epoch_string", "  anchor names no epoch"),
        ("refused_no_epoch_document", "  no epoch document for (session,id)"),
        ("refused_ambiguous_epoch", "  two epoch documents claim the pair"),
        ("refused_no_clock", "  no clock / no_time"),
        ("refused_non_finite_times", "  t0 or t1 non-finite"),
        ("refused_negative_extent", "  t1 < t0"),
        # OPEN, not solved. Printed beside the successes so the inheritance
        # decision has a measured size rather than an intuition.
        ("inheritance_candidates", "OPEN: derived_from an element with statements"),
        # Loss that stays on the retained source, counted rather than shrugged at.
        ("sources_with_app_block", "app provenance left on the source"),
        ("staged_ontology_nodes", "ontology terms staged with an empty node"),
        ("references_quarantined", "QUARANTINED: references"),
        ("statements_quarantined", "QUARANTINED: statements"),
        ("statements_withheld_lost_anchor", "WITHHELD (anchor quarantined)"),
        ("documents_appended", "documents appended"),
    ]),

    # #57 syncgraph half. Un-gates syncgraph -> clock_alignment_policy by
    # supplying the session-document id (a corpus-wide lookup). READ
    # `syncgraphs_seen` BESIDE `policies_folded`: 0 folded of 0 seen is a corpus
    # with no syncgraph, not a broken fold. The four refusal causes are never
    # collapsed into `refused_total` alone -- each is a different reason a
    # session id did not resolve to exactly one session document.
    ("clock_alignment_fold", "did2.convert.resolveClockAlignment", [
        ("documents_inspected", "documents inspected  <- THE DENOMINATOR"),
        ("documents_unreadable", "UNREADABLE"),
        ("session_documents_seen", "session documents indexed"),
        ("syncgraphs_seen", "syncgraph documents (0 seen is not 0 folded)"),
        ("refused_no_session_id", "refused: no base.session_id"),
        ("refused_no_session_document", "refused: no session document claims that id"),
        ("refused_ambiguous_session", "refused: two session documents claim it"),
        ("refused_migrator_declined", "refused: migrator declined after the stamp"),
        ("refused_total", "  refused TOTAL"),
        ("policies_folded", "clock_alignment_policy FOLDED"),
        ("extra_bodies_emitted", "  software entities appended"),
        ("fold_quarantined", "QUARANTINED on re-validation"),
        # The device-pair syncrule arm (filefind, commonTriggersOverlappingEpochs,
        # randomPulses): the two system names resolved BY NAME within the
        # rule's session, linked as from / to edges. READ `syncrules_seen`
        # and the per-class `_seen` rows BESIDE the folds. A name resolving to
        # zero or to several systems is a refusal, per rule and per name,
        # never a mint.
        ("syncrules_seen", "syncrule documents left by pass 1"),
        ("syncrule_filefind_seen", "  of which filefind"),
        ("syncrule_channel_rule_seen", "  of which commonTriggers / randomPulses"),
        ("syncrule_not_device_pair", "  other rules (not this arm's)"),
        ("syncrule_refused_no_session_id", "device-pair refused: no session (or the empty sentinel)"),
        ("syncrule_refused_no_system_name", "device-pair refused: a system not named"),
        ("syncrule_refused_name_missing", "device-pair refused: a name matches NO system"),
        ("syncrule_refused_name_ambiguous", "device-pair refused: a name matches SEVERAL systems"),
        ("syncrule_names_missing", "  names matching no system"),
        ("syncrule_names_ambiguous", "  names matching several systems"),
        ("syncrule_refused_no_device", "device-pair refused: a system names no device"),
        ("syncrule_names_no_device", "  names matching a system that names no device"),
        ("syncrule_refused_migrator_declined", "device-pair refused: migrator declined after the stamp"),
        ("syncrule_refused_total", "  device-pair refused TOTAL"),
        ("syncrule_configurations_folded", "syncrule configuration FOLDED (device pair)"),
        # [a rig's clock belongs to its device] (Jess Haley 2026-11-19): each
        # resolved end names the rig's device entity (no fallback to the
        # system, [unnamed rig is malformed], Jess Haley 2026-11-26)
        ("syncrule_ends_named_device", "  resolved ends naming the rig's DEVICE entity"),
        ("syncrule_software_emitted", "  software entities appended"),
        # a filefind rule's rigs' directed_relation ([rig clock alignment
        # shape] (2), Jess Haley 2026-12-11), counted apart from the software
        ("syncrule_rig_relations_emitted", "  rig clock alignment relations appended"),
        ("syncrule_fold_quarantined", "QUARANTINED device-pair folds (rule kept)"),
        # [a clock fact has one home] (Jess Haley 2026-12-19, DID-matlab
        # #707): a shared recording file alignment is stated by its device
        # relation alone. READ `clock_alignments_seen` beside the rows below.
        ("clock_alignments_seen", "clock_alignment documents seen  <- THE DENOMINATOR"),
        ("clock_alignments_shared_file_not_migrated", "  shared recording file: NOT MIGRATED (relation states it)"),
        ("clock_alignments_shared_file_kept_not_identity", "  shared recording file but not the identity: KEPT"),
        ("clock_alignments_relation_not_found", "  device relation not in the batch: KEPT"),
        # [a measured alignment is stored in one direction] (Jess Haley
        # 2026-12-19): READ `clock_alignments_sync_file_seen` beside the two
        ("clock_alignments_sync_file_seen", "synchronization file clock_alignment documents seen"),
        ("clock_alignments_reverse_not_migrated", "  reverse, the exact inverse of its forward: NOT MIGRATED"),
        ("clock_alignments_reverse_kept", "  reverse with no forward, or not its inverse: KEPT"),
    ]),
    # [a calculation's time is its data's extent] (Jess Haley 2026-12-27,
    # VH-Lab/DID-matlab#741): each calculation pass 1 timed "during the
    # session" is framed by the one epoch its inputs' data come from. READ
    # `on_session_time` FIRST: it is the denominator of every line under it.
    # A calculation not re-framed is listed in the migration report
    # (inputs_not_found) with its reason.
    ("calculation_time_fold", "did2.convert.resolveCalculationTimes", [
        ("documents_inspected", "documents inspected"),
        ("documents_unreadable", "UNREADABLE"),
        ("time_model", "the schema declares the time model (1) or not (0)"),
        ("calculations_seen", "calculations"),
        ("already_framed", "  not on the session's time (not touched)"),
        ("on_session_time", "  on the session's time  <- THE DENOMINATOR"),
        ("reframed", "REFRAMED by its inputs' epoch(s)"),
        ("reframed_input_time", "  by its inputs' own time"),
        ("reframed_epoch_during", "  during the epoch (no reading)"),
        ("reframed_several_epochs", "  during its inputs' several epochs (no reading)"),
        ("epoch_readings_not_combined", "  inputs' readings differ: not combined"),
        ("not_found", "NOT FOUND (listed in the migration report)"),
        ("not_found_no_input", "  names no input"),
        ("not_found_input_absent", "  an input is not in the batch"),
        ("not_found_input_session", "  an input is framed during the session"),
        ("not_found_input_other_frame", "  an input's frame is not an epoch"),
        ("not_found_input_no_time", "  an input has no time and names no epoch"),
        ("not_found_input_unresolved", "  an input calculation's extent not found"),
        ("not_found_cycle", "  inputs loop back to it"),
        ("rebuild_quarantined", "found, but did not validate: KEPT on the session"),
        ("times_added", "epoch times added"),
        ("migrated_before", "batch before"),
        ("migrated_after", "batch after"),
    ]),
    # [an unnamed probe stays carried as v1] (Jess Haley 2026-12-20,
    # DID-matlab #706): READ `entities_unnamed` and the refusals beside
    # `entities_carried`.
    ("unnamed_entity_carry", "did2.convert.carryUnnamedEntities", [
        ("documents_seen", "documents inspected  <- THE DENOMINATOR"),
        ("entities_seen", "entities (not session, dataset or epoch)"),
        ("interactions_seen", "interactions"),
        ("assertions_seen", "assertions"),
        ("entities_stated", "  placed by a participates in: not candidates"),
        ("entities_unnamed", "  named by no interaction in their session"),
        # VH-Lab/DID-matlab#726 ([time places statements, participation places
        # entities], Jess Haley 2026-12-22): placed by a participates in from
        # the v1 session instead of carried; the rest are carried as before
        ("entities_placed", "  PLACED by a participates in (v1 session), not carried"),
        ("participation_written", "  participates in relations written"),
        ("entities_carried", "  CARRIED whole as v1 (carry-206)"),
        ("assertions_carried", "  assertions about them, carried"),
        ("v1_sources_carried", "  v1 sources carried"),
        ("v2_documents_removed", "  v2 documents removed"),
        ("refused_pointed_at", "  refused: a v2 document points at it"),
        ("refused_no_v1_source", "  refused: no v1 source"),
        ("refused_source_shared", "  refused: its v1 source is shared"),
    ]),
]


# ===========================================================================
# WHERE THE EXPECTED PASS SET COMES FROM -- AND WHY IT IS NO LONGER THIS FILE
# ===========================================================================
#
# POST_PASSES above is a RENDER TABLE: it says how to print the counters a pass
# attaches, and nothing else. It used to double as the EXPECTED SET -- the
# denominator the post-pass block counts against -- and that made it a second
# hand-maintained copy of the harness's chain. It drifted, in the direction
# this project's errors always drift:
#
#     $ python3 -c "import sys; sys.path.insert(0,'tools'); \
#           import census_digest as c; print(len(c.POST_PASSES))"
#     7
#     $ grep -c "did2\.convert\.[A-Za-z_]*(" \
#           tests/+did2/+unittest/+helpers/runCorpusDiscovery.m
#     ... 9 batch post-passes + v1_to_v2
#
# The digest reported "2 expected in a V_eta run" while the harness composed
# NINE, and every pass the table omitted contributed no counter, no
# denominator, and not even a line saying it had not been read. That is
# `testCorpusPRED` again: a thing we run and never measure.
#
# So the expected set is DERIVED, from the two places that actually decide it:
#
#   1. THE CALL SITES THAT WRITE THE REPORTS THIS DIGEST READS. Those files ARE
#      the chain -- the digest renders artifacts they produced, so their calls
#      are the ground truth for "what ran". Both are scanned, not one, because
#      testCorpusPRED writes a report too and a chain that differs between them
#      is a finding rather than a detail.
#   2. THE CONVERT PACKAGE'S SIGNATURES. A batch post-pass is a function whose
#      FIRST ARGUMENT is the `result` struct v1_to_v2 returns -- the same
#      discriminator did2.unittest.testBatchPassWiring/batchPasses uses, and
#      for its stated reason: a hand-kept list is the thing that goes stale the
#      day a pass is added. It is what separates the nine post-passes from
#      `v1_to_v2` (first arg `v1Bodies`) without a hand-written exclusion list.
#
# NOTHING HERE FALLS BACK QUIETLY. If the sources cannot be read the census
# says the expected set was NOT DERIVED, names the path it tried, and marks the
# render table as a FLOOR -- a set that cannot, by construction, show a pass it
# omits. "Could not ask" and "asked and everything agreed" must not print the
# same; that is the whole subject of this block.

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The package the passes live in. Scanned by SIGNATURE, never by name list.
CONVERT_PKG = os.path.join("src", "did", "+did2", "+convert")

# The call sites that WRITE a *-summary.json. testFixtureCorpus composes the
# same chain but writes no report, so it is deliberately not here: this list is
# "the sites that produced the artifacts being digested", not "every caller".
REPORT_WRITING_CALL_SITES = (
    ("runCorpusDiscovery",
     os.path.join("tests", "+did2", "+unittest", "+helpers",
                  "runCorpusDiscovery.m")),
    ("testCorpusPRED",
     os.path.join("tests", "+did2", "+unittest", "testCorpusPRED.m")),
)

_PASS_CALL = re.compile(r"did2\.convert\.([A-Za-z_]\w*)\s*\(")
# runBatchPass(result, 'did2.convert.<fn>', '<reportField>', @(r) ...) -- the
# helper that also WRITES the report field, so this pairing is the only place
# the function name and its report key are stated together. A pass called BARE
# has no pairing here, and that absence is not an oversight in the scan.
#
# WHAT THAT ABSENCE DOES AND DOES NOT PROVE -- stated precisely 2026-08-11,
# because `pass_census_gate` now turns it into a red job and a gate's stated
# reason has to survive being read. This line used to end "it is the fact that
# the pass attaches no report at all". That overstates it: every pass in the
# package assigns `result.<key> = report;` in its own body
# (tools/test_batch_pass_wiring.py::test_no_pass_is_left_without_a_report --
# "9 pass(es) in 15 file(s), 0 with no report"), so a bare call would leave the
# report on `result`. What the absence DOES prove is that no report-writing call
# site names a field for the pass, so this digest has none to read, and that the
# call is unguarded at a site where runBatchPass.m records an unguarded throw as
# destroying the *-summary.json outright. Both are defects; neither is the
# stronger claim.
_BATCH_PASS_FIELD = re.compile(
    r"runBatchPass\s*\(\s*result\s*,\s*(?:\.\.\.\s*)?"
    r"'did2\.convert\.(\w+)'\s*,\s*'(\w+)'", re.S)


def strip_matlab_comments(text):
    """Drop %-comments and %{ %} blocks.

    DELIBERATELY CRUDE, AND THE DIRECTION OF ERROR IS THE POINT -- the same
    reasoning DID-schema's check_pipeline_parity.py states for its copy. It
    does not understand a `%` inside a string literal, so it can OVER-strip.
    Over-stripping can only hide a call, which makes the expected set SMALLER;
    a smaller expected set can only under-claim coverage, and under-claiming is
    visible (a pass renders and is not in the census). It can never invent a
    pass, and it can never produce the dangerous direction -- a census that
    says everything expected was seen when something was not.
    """
    out, in_block = [], False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("%{"):
            in_block = True
            continue
        if s.startswith("%}"):
            in_block = False
            continue
        if in_block or s.startswith("%"):
            continue
        out.append(re.sub(r"%.*$", "", line))
    return "\n".join(out)


def _read_text(path):
    try:
        with open(path, errors="replace") as fh:
            return fh.read()
    except OSError:
        return None


def batch_pass_signatures(root):
    """Every batch post-pass in +did2/+convert, found by SIGNATURE.

    Returns (names_set, info). A batch post-pass is
    `function <out> = <name>(result, ...)`. Plain string parsing rather than
    one regex, for the reason testBatchPassWiring/batchPassName records: its
    regex matched four files locally and zero in CI, and strfind has no
    dialect.

    info carries the denominator -- the directory scanned and how many .m files
    were read -- because zero files and zero matches are different facts and
    the loop cannot tell them apart after it has run.

    A pass whose source carries the WIRING-EXEMPT header line (the marker
    tools/test_batch_pass_wiring.py and testBatchPassWiring.m read) is
    deliberately composed by no call site; it is listed in info["exempt"] and
    left out of the set, so it is neither `unwired` nor expected in a report.
    """
    pkg = os.path.join(root, CONVERT_PKG)
    info = {"path": pkg, "files": 0, "exists": os.path.isdir(pkg),
            "exempt": []}
    if not info["exists"]:
        return set(), info
    names = set()
    for name in sorted(os.listdir(pkg)):
        if not name.endswith(".m"):
            continue
        text = _read_text(os.path.join(pkg, name))
        if text is None:
            continue
        info["files"] += 1
        fn = _batch_pass_name(text.splitlines()[0] if text else "")
        if fn and _WIRING_EXEMPT.search(text):
            info["exempt"].append(fn)
        elif fn:
            names.add(fn)
    return names, info


_WIRING_EXEMPT = re.compile(r"^%\s*WIRING-EXEMPT:\s*(\S[^\n\r]*)$", re.M)


def _batch_pass_name(sig):
    """The function name in SIG, when SIG is a batch post-pass signature."""
    sig = sig.strip()
    if not sig.startswith("function"):
        return ""
    eq, op = sig.find("="), sig.find("(")
    cl = sig.rfind(")")
    if eq < 0 or op < 0 or cl < 0 or op < eq:
        return ""
    cand = sig[eq + 1:op].strip()
    if not cand.isidentifier():
        return ""
    args = sig[op + 1:cl].split(",")
    if not args or args[0].strip() != "result":
        return ""
    return cand


def call_site_chain(path):
    """The did2.convert.* chain one call site composes, in call order.

    Returns (ordered_names, {fn: report_field}, info). A CALL, not a mention:
    the identifier must be followed by `(`. That matters here -- the harness
    also carries the pass names as QUOTED STRINGS (in its own printBatchPasses
    table and in every runBatchPass argument), and a scan that accepted those
    would report a chain assembled from a table rather than from code.
    """
    info = {"path": path, "exists": os.path.isfile(path), "lines": 0}
    text = _read_text(path)
    if text is None:
        return [], {}, info
    info["lines"] = len(text.splitlines())
    body = strip_matlab_comments(text)
    order = []
    for m in _PASS_CALL.finditer(body):
        if m.group(1) not in order:
            order.append(m.group(1))
    fields = {fn: field for fn, field in _BATCH_PASS_FIELD.findall(body)}
    return order, fields, info


_CHAIN_CACHE = {}


def harness_pass_chain(root=None, _cache=True):
    """The expected batch-post-pass set, DERIVED. Never a hand-kept list.

    Returns a dict:
        derived            bool -- False means the sources could not be read
        chain              [fn, ...] in call order, batch post-passes only
        fields             {fn: report field} for the passes that attach one
        sites              [{label, path, exists, lines, chain}, ...]
        package            the signature-scan info + the names it found
        site_disagreement  [(fn, [labels that call it])] when the two report-
                           writing call sites do not compose the same chain
        called_not_a_pass  did2.convert.* called but not a batch post-pass by
                           signature (v1_to_v2 is the expected member)
        unwired            batch post-passes the call sites do not compose
    """
    root = root or REPO_ROOT
    if _cache and root in _CHAIN_CACHE:
        return _CHAIN_CACHE[root]

    pkg_passes, pkg_info = batch_pass_signatures(root)
    sites, union, fields = [], [], {}
    called_by = {}
    for label, rel in REPORT_WRITING_CALL_SITES:
        order, site_fields, info = call_site_chain(os.path.join(root, rel))
        info["label"] = label
        info["chain"] = order
        sites.append(info)
        for fn in order:
            called_by.setdefault(fn, []).append(label)
            if fn not in union:
                union.append(fn)
        fields.update(site_fields)

    readable = [s for s in sites if s["exists"]]
    derived = bool(readable) and pkg_info["exists"] and bool(pkg_passes)

    chain = [fn for fn in union if fn in pkg_passes]
    called_not_a_pass = [fn for fn in union if fn not in pkg_passes]
    labels = [s["label"] for s in readable]
    site_disagreement = [
        (fn, sorted(called_by.get(fn, [])))
        for fn in chain
        if len(labels) > 1 and sorted(called_by.get(fn, [])) != sorted(labels)
    ]
    out = {
        "derived": derived,
        "chain": chain,
        "fields": {fn: fields[fn] for fn in chain if fn in fields},
        "sites": sites,
        "package": dict(pkg_info, passes=sorted(pkg_passes)),
        "site_disagreement": site_disagreement,
        "called_not_a_pass": called_not_a_pass,
        "unwired": sorted(pkg_passes - set(chain)),
    }
    if _cache:
        _CHAIN_CACHE[root] = out
    return out


def post_pass_expectations(chain=None):
    """Zip the DERIVED chain against the render table. One row per pass.

    Each row is a dict:
        fn          the did2.convert function name
        field       the report key it attaches, or None if it attaches none
        rows        the render table's counter rows, or None
        state       'renderable'   -- attaches a report and this file can print it
                    'unrendered'   -- attaches a report, no render rows here
                    'unmeasured'   -- attaches NO report struct at all
        in_table    whether POST_PASSES carries an entry for it

    THE `unmeasured` ROW IS THE WHOLE POINT. A pass that runs and attaches no
    report contributes nothing to any artifact, so the ONLY way it can appear
    in this digest is for the expected set to name it and for the renderer to
    print it as unmeasured. Omitting it makes "ran and reported nothing" and
    "did not run" the same output, which is the `silentLoss` defect exactly.

    When the chain could NOT be derived, the render table is used as a FLOOR
    and every row is marked so -- see render_pass_census.
    """
    chain = chain or harness_pass_chain()
    by_fn = {}
    for name, fn, rows in POST_PASSES:
        by_fn[fn.split(".")[-1]] = (name, rows)

    expectations, seen = [], set()
    order = chain["chain"] if chain["derived"] else []
    for fn in order:
        seen.add(fn)
        field = chain["fields"].get(fn)
        entry = by_fn.get(fn)
        if entry is None:
            state = "unmeasured" if field is None else "unrendered"
            expectations.append({"fn": fn, "field": field, "rows": None,
                                 "state": state, "in_table": False})
            continue
        name, rows = entry
        # The render table's key and the harness's runBatchPass key are two
        # statements of the same fact. If they disagree the table's key is the
        # one the report actually carries, so it wins -- but the disagreement
        # is recorded rather than smoothed over.
        expectations.append({"fn": fn, "field": name, "rows": rows,
                             "state": "renderable", "in_table": True,
                             "field_mismatch": (field is not None
                                                and field != name)})
    # Anything the render table names that the derived chain does NOT contain.
    # STALE IN THE REASSURING DIRECTION: it renders counters for a pass no
    # report-writing call site composes, which reads as coverage.
    for name, fn, rows in POST_PASSES:
        short = fn.split(".")[-1]
        if short in seen:
            continue
        expectations.append({"fn": short, "field": name, "rows": rows,
                             "state": "renderable" if not chain["derived"]
                             else "not_in_chain", "in_table": True,
                             "derived": chain["derived"]})
    return expectations


def render_pass_census(out, chain=None, indent="  "):
    """The pass census, printed as part of the digest's leading denominator.

    RULE 5: how many passes were expected, where that number came from, how
    many of them can be measured at all, and how many cannot -- before any
    per-pass detail anywhere in the report.
    """
    chain = chain or harness_pass_chain()
    p = lambda s="": out.append(indent + s if s else "")
    exp = post_pass_expectations(chain)

    if not chain["derived"]:
        p("BATCH POST-PASS CENSUS: EXPECTED SET **NOT DERIVED**")
        for site in chain["sites"]:
            p("  call site %-20s %s" % (
                site.get("label", "?"),
                site["path"] if site["exists"] else
                "NOT FOUND: %s" % site["path"]))
        pkg = chain["package"]
        p("  convert package  %s (%d .m file(s), %d batch post-pass "
          "signature(s))" % (pkg["path"] if pkg["exists"]
                             else "NOT FOUND: %s" % pkg["path"],
                             pkg["files"], len(pkg["passes"])))
        p("  FALLING BACK to this file's render table: %d pass(es). That set "
          "is a FLOOR." % len(POST_PASSES))
        p("  It cannot show a pass it omits, which is the exact condition the")
        p("  derivation exists to remove. Treat every 'all present' below as")
        p("  'all present OF THE ONES THIS TABLE KNOWS ABOUT'.")
        return exp

    renderable = [e for e in exp if e["state"] == "renderable"]
    unrendered = [e for e in exp if e["state"] == "unrendered"]
    unmeasured = [e for e in exp if e["state"] == "unmeasured"]
    stale = [e for e in exp if e["state"] == "not_in_chain"]

    p("BATCH POST-PASS CENSUS (the expected set, derived -- not a list in this "
      "file)")
    for site in chain["sites"]:
        p("  DENOMINATOR: %-20s %d line(s), %d pass(es) composed  [%s]"
          % (site.get("label", "?"), site["lines"], len(site["chain"]),
             site["path"] if site["exists"] else "NOT FOUND"))
    pkg = chain["package"]
    p("  DENOMINATOR: %d .m file(s) in %s, %d batch post-pass signature(s)"
      % (pkg["files"], CONVERT_PKG, len(pkg["passes"])))
    p("  EXPECTED %d pass(es): %d with counters this digest renders, "
      "%d UNMEASURED" % (len(chain["chain"]), len(renderable) + len(unrendered),
                         len(unmeasured)))
    if unmeasured:
        p("  *** %d PASS(ES) RUN AND ARE MEASURED BY NOTHING:" % len(unmeasured))
        for e in unmeasured:
            p("  ***   did2.convert.%s" % e["fn"])
        p("  *** They attach no report struct to `result`, so no counter, no")
        p("  *** denominator and no failure of theirs can reach a corpus")
        p("  *** artifact. Every figure in this digest describes a migration")
        p("  *** that INCLUDED them and measured none of their work.")
    if unrendered:
        p("  *** %d PASS(ES) ATTACH A REPORT THIS DIGEST HAS NO ROWS FOR:"
          % len(unrendered))
        for e in unrendered:
            p("  ***   did2.convert.%s -> result.%s" % (e["fn"], e["field"]))
    if stale:
        p("  *** %d RENDER-TABLE ENTR(IES) NAME A PASS NO REPORT-WRITING CALL"
          % len(stale))
        p("  *** SITE COMPOSES -- stale in the reassuring direction:")
        for e in stale:
            p("  ***   %s (did2.convert.%s)" % (e["field"], e["fn"]))
    if chain["site_disagreement"]:
        p("  *** THE TWO REPORT-WRITING CALL SITES DO NOT COMPOSE THE SAME")
        p("  *** CHAIN. A report from one is not comparable with the other:")
        for fn, who in chain["site_disagreement"]:
            p("  ***   %-28s composed only by: %s" % (fn, ", ".join(who)))
    if chain["unwired"]:
        p("  %d batch post-pass(es) exist in the package and are composed by "
          "NEITHER" % len(chain["unwired"]))
        p("  report-writing call site: %s" % ", ".join(chain["unwired"]))
    if chain["called_not_a_pass"]:
        p("  not counted (did2.convert.* called but not a batch post-pass by "
          "signature): %s" % ", ".join(chain["called_not_a_pass"]))
    return exp


def pass_census_gate(chain=None, out=None):
    """The pass census as an EXIT CODE, not a banner. Returns the sentinels.

    Until 2026-08-11 this census DETECTED the condition, PRINTED it in three
    places with three *** banners, and exited 0. A batch post-pass that runs
    over a whole corpus and attaches no report struct was therefore a warning
    nobody had to act on -- and a warning nobody has to act on is how
    `resolveDeferredBaths` and `resolveDatasetEntities` mutated every corpus for
    months while measuring nothing.

    ONE GATE, EVALUATED ONCE, THOUGH THE CONDITION IS PRINTED IN THREE PLACES.
    `render_pass_census` (the leading denominator), `render_post_passes` (once
    per corpus) and `rollup_post_passes` (cross-corpus) all read the SAME
    `post_pass_expectations`. They are three RENDERINGS of one derived fact, not
    three measurements. Failing at each site would count one defect three times
    for a six-corpus run and once for a one-corpus run, making the number of
    findings a property of how many reports were downloaded.

    ----------------------------------------------------------------------
    THE FOUR CONDITIONS, AND WHY EACH IS ARMED SEPARATELY
    ----------------------------------------------------------------------
    They are NOT swept into one sentinel because they are not one defect.

    `unmeasured`  -- the chain composes the pass and no call site pairs it with
        a report field. SEVERITY: the highest here. Nothing about the pass can
        reach any artifact, so no later instrument can recover it.
        MEASURED BEFORE ARMING: 0 of 9.
        PRECISION, because the gate's wording has to be defensible: what is
        actually observed is that no `runBatchPass(result, 'did2.convert.<fn>',
        '<field>', ...)` pairing exists at a report-writing call site. Every
        pass in the package today ALSO assigns `result.<key> = report;` itself
        (tools/test_batch_pass_wiring.py::test_no_pass_is_left_without_a_report:
        "9 pass(es) in 15 file(s), 0 with no report"), so a BARE call would
        leave the report on `result` and the older wording "attaches no report
        struct at all" would overstate it. It is a defect at a report-writing
        call site either way, and for the reason runBatchPass.m states: an
        unguarded throw there means NO `<corpus>-summary.json` is written at
        all. The gate says what it saw and lets the reader draw the rest.

    `unrendered`  -- the pass attaches a report and this file has no rows for
        it. LOWER SEVERITY, and deliberately a different sentinel: the numbers
        ARE in the artifact, so the loss is recoverable by reading the zip. It
        is armed anyway because the digest is the only place that holds both
        halves of the fact, and because the objection recorded against gating it
        (tools/test_batch_pass_wiring.py: rows written badly to make a red test
        green) is SPENT -- the three passes that motivated it now have entries.
        MEASURED BEFORE ARMING: 0 of 9.
        NOTE, not acted on here: the equivalent check in
        test_batch_pass_wiring.py runs on the ~2-minute gate while this one runs
        at the end of the ~1-2h corpus job. Same condition, much slower
        feedback. Moving it is a change to that file and is not made here.

    `stale`       -- this file's render table names a pass NO report-writing
        call site composes. It is the reassuring direction: counters printed for
        a pass that does not run read as coverage.
        MEASURED BEFORE ARMING: 0.

    `not derived` -- the sources could not be read. THIS ONE IS DIFFERENT IN
        KIND and is the reason the other three are skipped rather than passed
        below: on that path `post_pass_expectations` marks every render-table
        row `renderable`, so the three counts are 0 BY CONSTRUCTION. A table
        cannot name a pass it omits. Reporting those zeros as clean would be
        `silentLoss` exactly -- an instrument that read nothing printing the
        same output as one that read everything and agreed.
        So the three content gates report NOT EVALUATED, and the failure is
        raised against the DERIVATION itself. That is not a conclusion drawn
        from floor data; it is the statement that the gate could not be
        evaluated, which is the same class of failure as MISSING_REPORTS.
        MEASURED BEFORE ARMING: derived == True.
    """
    chain = chain or harness_pass_chain()
    exp = post_pass_expectations(chain)
    p = (lambda s="": out.append(s)) if out is not None else (lambda s="": None)

    p("")
    p("BATCH POST-PASS GATE (armed 2026-08-11; this census used to print and "
      "exit 0)")

    # RULE 5. The denominator, first and unconditionally -- and on the
    # not-derived path the denominator is the whole finding, so it is stated
    # before the verdict rather than beside it.
    if not chain["derived"]:
        p("  DENOMINATOR: expected set **NOT DERIVED**. %d row(s), all of them "
          "from this" % len(exp))
        p("  file's own render table, used as a FLOOR.")
        for site in chain["sites"]:
            p("    call site %-20s %s" % (
                site.get("label", "?"),
                site["path"] if site["exists"] else "NOT FOUND: %s"
                % site["path"]))
        pkg = chain["package"]
        p("    convert package      %s"
          % (pkg["path"] if pkg["exists"] else "NOT FOUND: %s" % pkg["path"]))
        p("  *** unmeasured / unrendered / stale: **NOT EVALUATED**, not 0.")
        p("  *** On this path every row is `renderable` BY CONSTRUCTION, so a")
        p("  *** zero would be a property of the table and not a fact about the")
        p("  *** harness. Printing it as clean is the silentLoss shape.")
        p("  *** FAILING on the derivation itself: a gate that cannot be")
        p("  *** evaluated has not agreed with anything, exactly as a digest")
        p("  *** with no reports has not agreed with the corpora.")
        return [PASS_SET_NOT_DERIVED]

    unmeasured = [e for e in exp if e["state"] == "unmeasured"]
    unrendered = [e for e in exp if e["state"] == "unrendered"]
    stale = [e for e in exp if e["state"] == "not_in_chain"]
    renderable = [e for e in exp if e["state"] == "renderable"]

    p("  DENOMINATOR: %d expectation row(s) classified from a DERIVED expected "
      "set" % len(exp))
    p("               of %d pass(es) composed by %d report-writing call site(s)"
      % (len(chain["chain"]), len(chain["sites"])))
    p("    %3d renderable   %3d UNMEASURED   %3d UNRENDERED   %3d STALE TABLE "
      "ENTR(IES)" % (len(renderable), len(unmeasured), len(unrendered),
                     len(stale)))

    findings = []
    if unmeasured:
        findings.append(UNMEASURED_PASSES)
        p("  *** GATE FAILED -- %d pass(es) run and are measured by nothing:"
          % len(unmeasured))
        for e in unmeasured:
            p("  ***   did2.convert.%s" % e["fn"])
        p("  *** No report-writing call site pairs these with a report field")
        p("  *** via did2.unittest.helpers.runBatchPass, so this digest has no")
        p("  *** field to read and an unguarded throw in one of them would")
        p("  *** destroy the *-summary.json the run exists to produce.")
        p("  *** FIX: wrap the call in runBatchPass(result, "
          "'did2.convert.<fn>', '<field>', ...)")
        p("  *** and add the field to POST_PASSES in tools/census_digest.py.")
    if unrendered:
        findings.append(UNRENDERED_PASSES)
        p("  *** GATE FAILED -- %d pass(es) attach a report this digest has no "
          "rows for:" % len(unrendered))
        for e in unrendered:
            p("  ***   did2.convert.%s -> result.%s" % (e["fn"], e["field"]))
        p("  *** The numbers ARE in the artifact and nothing prints them, which")
        p("  *** is the epochMint defect: a measurement nobody can see without")
        p("  *** downloading a zip.")
        p("  *** FIX: add a POST_PASSES entry with a row per counter.")
    if stale:
        findings.append(STALE_PASS_TABLE)
        p("  *** GATE FAILED -- %d render-table entr(ies) name a pass NO "
          "report-writing" % len(stale))
        p("  *** call site composes. Stale in the REASSURING direction: this")
        p("  *** file would print counters for a pass that does not run.")
        for e in stale:
            p("  ***   %s (did2.convert.%s)" % (e["field"], e["fn"]))
        p("  *** FIX: remove the entry, or wire the pass into the call sites.")
    if not findings:
        p("  GATE PASSED: every composed pass is paired with a report field and "
          "rendered here,")
        p("  and this file's render table names no pass the call sites do not "
          "compose.")
    return findings


# --- THE METADATA TIER ----------------------------------------------------
#
# WHY THESE CLASSES ARE COUNTED, AND WHY THE CO-OCCURRENCE IS THE MEASUREMENT.
#
# `metadata_editor` and the openMINDS dataset graph are written on INDEPENDENT
# paths in NDI, and neither path reads or removes the other's store:
#
#   +ndi/+database/+metadata_ds_core/saveEditor2Doc.m:11-23
#       docName = ['metadata_editor'];  ... ndi.document(docName, ...)
#       -- written on the editor app's window-CLOSE.
#   +ndi/+database/+metadata_app/+fun/save_dataset_docs.m:12
#       ndi.query('openminds.matlab_type','exact_string',
#                 'openminds.core.products.Dataset')
#       -- the openMINDS graph, written on the Save BUTTON.
#
# On the V_eta side `+migrators_j/metadata_editor.m` is the ONLY migrator that
# emits the dataset / person / organization / funding / publication tier
# (`grep -rln "'person'" src/did/+did2/+convert/` matches that one file), and
# there is no migrator for the bare `openminds` class at all. So a dataset that
# has the graph and NO metadata_editor document migrates with its authors,
# funding and publications unmigrated -- and nothing in this digest could say
# whether that combination occurs, because the counts sat unread in `by_class`.
#
# THE COUNTS COME FROM THE v1 SOURCE CENSUS, not from the top-level `by_class`.
# That is not a detail: the top-level table is the MIGRATED-OUTPUT histogram, in
# which `metadata_editor` is absent precisely WHEN IT MIGRATED SUCCESSFULLY.
# Reading absence there as "the corpus has no editor document" would invert the
# finding.
METADATA_EDITOR_CLASS = "metadata_editor"
# The bare `openminds` class IS the dataset-graph store -- it is the class
# save_dataset_docs.m queries and removes. The siblings below are the
# subject/stimulus/element bundles: a different tier, counted for context and
# deliberately NOT folded into the graph total.
OPENMINDS_GRAPH_CLASS = "openminds"
OPENMINDS_SIBLING_CLASSES = ("openminds_element", "openminds_stimulus",
                             "openminds_subject")
METADATA_TIER_CLASSES = ((METADATA_EDITOR_CLASS, OPENMINDS_GRAPH_CLASS)
                         + OPENMINDS_SIBLING_CLASSES)
# What the metadata_editor migrator emits. Printed from the migrated-output
# `by_class` beside the source counts, so "the source document was there" and
# "the tier got built" are separate, visible facts.
METADATA_TIER_EMITTED = ("dataset", "person", "organization", "funding",
                         "publication", "web_resource")


def norm_class(name):
    """Lowercase, underscores stripped -- the mechanical demo_ndi check.

    V_eta is snake_case, NDI is camelCase, and `did2.validate.sourceCensus`
    normalises its `by_class` keys THE SAME WAY (`normClass`: lower + strip
    underscores), so its table is keyed `metadataeditor`, not `metadata_editor`.
    A lookup that used the pretty spelling would return nothing and print 0 --
    a zero that is a property of the query, which is the exact failure that
    dispositioned `demo_ndi` as DELETE off a grep against a repository that has
    never contained that string.

    The top-level `by_class` is keyed by the real class name instead, so BOTH
    sides are normalised here rather than picking one spelling.
    """
    return str(name).replace("_", "").lower()


def normalised_class_index(table):
    """{normalised class name: {"count": int, "keys": [original keys]}}.

    Keys that collide under normalisation are SUMMED and both spellings kept,
    so a table carrying two spellings of one class cannot silently drop one.
    """
    index = {}
    if not isinstance(table, dict):
        return index
    for key, value in table.items():
        try:
            n = int(value)
        except (TypeError, ValueError):
            continue
        entry = index.setdefault(norm_class(key), {"count": 0, "keys": []})
        entry["count"] += n
        entry["keys"].append(key)
    return index


def class_count(index, name):
    entry = index.get(norm_class(name))
    return entry["count"] if entry else 0


def metadata_tier(r):
    """Read one report's metadata-tier counts out of the v1 source census.

    Returns a dict whose `measured` flag is the point of the whole function: a
    corpus that contributed NO readable census must not be renderable as a row
    of zeros. That distinction is the thing this project has shipped the
    absence of twice (`silentLoss` printing "0 empty edges" while reading
    nothing; the digest repeating it), so it is a separate field rather than a
    convention about what a zero means.
    """
    sc = r.get("source_census") or {}
    if not sc:
        return {"measured": False,
                "why": "this report carries no v1 source census block"}
    if "audit_failed" in sc:
        return {"measured": False,
                "why": "the v1 source census FAILED (%s)" % sc["audit_failed"]}
    total = sc.get("total_docs")
    if not isinstance(total, int) or total <= 0:
        return {"measured": False,
                "why": "the v1 source census read %s document(s)" % total}

    index = normalised_class_index(sc.get("by_class"))
    counts = dict((cls, class_count(index, cls)) for cls in METADATA_TIER_CLASSES)
    known = set(norm_class(c) for c in METADATA_TIER_CLASSES)
    extras = {}
    for key, entry in index.items():
        if key.startswith("openminds") and key not in known:
            extras["/".join(entry["keys"])] = entry["count"]

    editor = counts[METADATA_EDITOR_CLASS]
    graph = counts[OPENMINDS_GRAPH_CLASS]
    if graph and editor:
        verdict = "BOTH"
    elif graph:
        verdict = "GRAPH WITHOUT EDITOR"
    elif editor:
        verdict = "EDITOR WITHOUT GRAPH"
    else:
        verdict = "NEITHER"
    return {"measured": True, "source_total": total,
            "skipped": sc.get("skipped_docs", "?"),
            "counts": counts, "extras": extras,
            "editor": editor, "graph": graph, "verdict": verdict}


def render_metadata_tier(r, out):
    """Render one corpus's metadata-tier co-occurrence."""
    p = lambda s="": out.append(s)

    p("  METADATA TIER: metadata_editor vs the openMINDS dataset graph")
    m = metadata_tier(r)
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed for this corpus. A corpus that contributed")
        p("      no readable census and a corpus that contributed a ZERO are")
        p("      different facts and must not print identically.")
        return

    p("      DENOMINATOR: from the v1 SOURCE census -- %s doc(s) read, "
      "%s unreadable" % (m["source_total"], m["skipped"]))
    for cls in METADATA_TIER_CLASSES:
        if cls == METADATA_EDITOR_CLASS:
            note = "   <- the editor store (saveEditor2Doc)"
        elif cls == OPENMINDS_GRAPH_CLASS:
            note = "   <- the dataset graph store (save_dataset_docs)"
        else:
            note = "   (subject/stimulus tier, not the dataset graph)"
        p("      %8d  %-22s%s" % (m["counts"][cls], cls, note))
    if m["extras"]:
        for key, n in sorted(m["extras"].items(), key=lambda kv: (-kv[1], kv[0])):
            p("      %8d  %-22s   <- ANOTHER openminds_* class, not in the "
              "expected list" % (n, key))
    else:
        p("      (no openminds_* class outside the expected list)")

    p("      CO-OCCURRENCE: graph=%d, editor=%d -> %s"
      % (m["graph"], m["editor"], m["verdict"]))
    if m["verdict"] == "GRAPH WITHOUT EDITOR":
        # THIS BANNER SAID THE TIER "migrates NOWHERE" AND BOTH OF ITS REASONS
        # WERE FALSE WHEN IT PRINTED, with the refutation eight lines below it
        # in its own output. Measured 2026-08-11:
        #
        #   $ ls src/did/+did2/+convert/+migrators_j/openminds.m
        #   src/did/+did2/+convert/+migrators_j/openminds.m      <- ee7f325
        #   $ grep -rln "'web_resource'" src/did/+did2/+convert/+migrators_j/
        #   .../dataset_remote.m                                 <- not only
        #   .../metadata_editor.m                                   metadata_editor
        #   $ git merge-base --is-ancestor 47e70bd 7ed9cda   # exit 0
        #
        # `resolveOpenmindsCitations` was an ancestor of the very run that
        # printed this, and its own counters sit directly underneath.
        #
        # It is this repository's house error INVERTED -- it alarms instead of
        # reassuring -- and that is not a lesser fault. It sent a reader after a
        # migrator that already existed and put "live data loss" at the top of a
        # decision list. A counter states what it counted; it does not get to
        # conclude what migrates.
        p("      *** this corpus carries `openminds` document(s) and NO")
        p("      *** metadata_editor document.")
        p("      *** WHAT THAT DOES AND DOES NOT MEAN. It does NOT by itself")
        p("      *** mean a citation graph is present: the bare `openminds`")
        p("      *** class has more than one writer, and `+haley/doImport.m`")
        p("      *** emits strain-assembly documents under the same class name.")
        p("      *** It does NOT mean the tier has no migrator -- read the")
        p("      *** `openminds_citations` block below for what was actually")
        p("      *** consumed, and the migrated `by_class` line for what landed.")
        p("      *** A zero there with 0 roots seen is 'no citation graph in")
        p("      *** this corpus', NOT 'the facts were dropped'.")

    by_class = r.get("by_class")
    if not isinstance(by_class, dict):
        p("      migrated dataset tier: NOT MEASURED -- this report carries no "
          "by_class")
    else:
        emitted = normalised_class_index(by_class)
        p("      migrated dataset tier (from the MIGRATED-OUTPUT by_class): %s"
          % ", ".join("%s=%d" % (c, class_count(emitted, c))
                      for c in METADATA_TIER_EMITTED))


# --- THE EPOCH ASSOCIATION (#72) ------------------------------------------
#
# WHAT IS BEING MEASURED AND WHY IT HAD NO COUNTER.
#
# The team settled (2026-08-10) that a statement reaches its epoch through a
# REFERENCE CHAIN, not a direct edge:
#
#     subject_interaction --time_reference_#--> relative_reference
#                         --relative_to-------> epoch
#
# `min_count: 1` guarantees the family EXISTS and `relative_reference.
# relative_to` is REQUIRED, so a POPULATED reference resolves. But
# `subject_interaction.time_reference_#` is `mustBeNonEmpty: false`, so
# `time_reference_1 = ''` SATISFIES the family and reaches nothing -- and the
# armed RequiredDependencies gate keys on `mustBeNonEmpty`, so it does not fire.
# Between them the two existing silent-loss checks step over exactly that
# document: the family check asks HOW MANY members exist and ignores what they
# hold, and the empty-edge check excludes numbered families by construction.
#
# MEASUREMENT ONLY. Nothing here or in silentLoss tightens a schema, arms a
# gate or changes what quarantines.
#
# The rows are printed from THIS list, not from whatever keys the report
# happens to carry, so a counter the report lacks prints "(absent)" instead of
# vanishing -- the same rule the post-pass block follows, and for the same
# reason: a missing counter and a zero counter are different facts.
EPOCH_ASSOCIATION_FAMILY = [
    ("family_docs_declaring", "document(s) whose CLASS declares a time-reference family"),
    ("family_docs_absent", "  carry NO member (cardinality -- reported separately above)"),
    ("family_docs_present", "  carry >= 1 member"),
    ("family_docs_all_empty", "    <-- REACH NOTHING: every member blank"),
    ("family_docs_populated", "    >= 1 populated member"),
    ("family_members_total", "members: total"),
    ("family_members_empty", "members: BLANK"),
    ("family_members_populated", "members: populated"),
]
EPOCH_ASSOCIATION_EDGES = [
    ("epoch_documents", "`epoch` document(s) in this batch"),
    ("epoch_id_docs_declaring", "document(s) whose CLASS declares an epoch_id edge"),
    ("epoch_id_edges_present", "epoch_id edge(s) found"),
    ("epoch_id_resolved", "  RESOLVED -- names a document in this batch"),
    ("epoch_id_resolved_not_epoch", "    of those, the target is NOT an epoch"),
    ("epoch_id_empty", "  EMPTY -- names nothing"),
    ("epoch_id_unresolved_in_batch", "  NOT IN THIS BATCH -- see the note below"),
]
EPOCH_ASSOCIATION_CHAIN = [
    ("chain_docs_examined", "document(s) with a POPULATED member"),
    ("chain_docs_reaching_epoch", "  REACH AN EPOCH   <-- the number the decision rests on"),
    ("chain_docs_reaching_no_epoch", "  terminate at a definite non-epoch document"),
    ("chain_docs_undetermined", "  UNDETERMINED -- left the batch, or too deep"),
    ("chain_members_examined", "member(s) examined, of which:"),
    ("chain_member_reaches_epoch", "  reach an epoch"),
    ("chain_member_reaches_other", "  terminate elsewhere"),
    ("chain_member_unresolved", "  target not in this batch"),
    ("chain_member_incomplete", "  every branch left the batch"),
    ("chain_member_not_a_reference", "  target is not a time reference at all"),
    ("chain_member_anchor_absent", "  reference declares no anchor edge (terminal by design)"),
    ("chain_member_anchor_empty", "  reference's REQUIRED anchor is blank"),
    ("chain_member_depth_exceeded", "  chain longer than max_depth"),
    ("chain_member_unclassified", "  UNCLASSIFIED -- a state with no counter"),
]


# --- THE EDGES NDI REQUIRES AND V_eta DOES NOT ----------------------------
#
# A SEPARATE BUCKET, NEVER SUMMED WITH THE REAL REQUIRED-EDGE CENSUS.
#
# `silentLoss/requiredDependencies` returns names only for edges declared
# `mustBeNonEmpty` in the V_eta chain, so an edge V_eta RELAXED is not counted
# as zero -- it is not looked at. "0 empty required edges across 627,526
# documents" is therefore SILENT about that whole set. This block renders the
# set. It is REPORT ONLY: the fact travels as a separate schema key
# (`ndi_mustBeNonEmpty`, stamped by DID-schema's tools/ndi_required_stamp.py)
# that nothing validates or gates on.
#
# The two facts are kept apart in every line of output because merging them
# would make the ARMED gate's number unreadable: one is "an edge our schema
# requires is blank", the other is "an edge NDI requires is blank while we
# permit it". Those rank differently and are repaired differently.
NDI_REQUIRED_DENOMINATOR = [
    # THE THREE DOCUMENT STATES, which partition docs_inspected exactly:
    # unreadable (vBodies could not parse it) + unclassifiable (it parsed and
    # carries no document_class) + classified. They are rendered together
    # because the middle one is the state that reads as "clean" when it is
    # omitted -- a document that parsed and was still never looked at.
    ("docs_unclassifiable", "documents with no document_class (NOT looked at)"),
    ("docs_classified", "documents classified"),
    ("classes_carrying_the_marker", "classes whose chain carries the marker"),
    ("relaxed_classes", "classes declaring a RELAXED edge"),
    ("relaxed_edges_declared", "distinct (class, edge) pairs relaxed"),
    ("docs_declaring_a_relaxed_edge", "documents declaring one"),
    ("edges_examined", "edge occurrences examined"),
    ("edges_populated", "  populated"),
    ("edges_empty", "  EMPTY  <-- the count"),
]

# THE IDENTITY LISTS, and the counter each one pairs with.
#
# WHY THEY EXIST. `relaxed_classes` and `relaxed_edges_declared` are counts of
# distinct things, and for a long time they were ALL that survived: silentLoss
# built the two seen-sets over a whole corpus and reported `.Count`, so a
# six-corpus run could say "7 of the schema's divergences were exercised" and
# nothing anywhere -- no log, no artifact, no re-run -- could say WHICH seven.
# The complement is the interesting half (a divergence no corpus touches is
# UNMEASURED, not clean), and a complement cannot be taken against an integer.
#
# The counts are unchanged and still mean what they meant; these lists are
# additional. `len(names) == count` is therefore an invariant of a report that
# carries both, and the renderer CHECKS it -- a names list that quietly went
# short would otherwise shrink the union and read as progress.
NDI_REQUIRED_NAME_FIELDS = [
    ("relaxed_class_names", "relaxed_classes",
     "class(es) declaring a relaxed edge"),
    ("relaxed_edge_names", "relaxed_edges_declared",
     "(class, edge) pair(s) relaxed"),
]


def ndi_required_names(nd, field, count_field):
    """Read ONE identity list out of an NDI-required block.

    The distinction this function exists to preserve: a report that PREDATES
    the identity export carries no list at all, and that is not the same fact
    as a list that came back empty. An absent list must never be rendered as
    `[]`, summed into a union as nothing, or counted as a corpus that
    contributed -- exactly the rule the legacy-vintage and post-pass blocks
    already apply one level up.

    Returns a dict with `measured`, plus `names`/`drift` when measured and
    `why` when not.
    """
    if not isinstance(nd, dict):
        return {"measured": False,
                "why": "the block it would live in is malformed"}
    if field not in nd:
        return {"measured": False,
                "why": "this report predates the identity export -- it carries "
                       "`%s` and not `%s`" % (count_field, field)}
    v = nd[field]
    if isinstance(v, str):
        # Defensive: a single-element list is the only shape MATLAB emits for a
        # cell (jsonencode writes a cell as a JSON array whatever its length),
        # but a bare string would otherwise iterate character by character and
        # produce a union of letters.
        v = [v]
    if not isinstance(v, list):
        return {"measured": False,
                "why": "`%s` is malformed (%s)" % (field, type(v).__name__)}
    names = [x for x in v if isinstance(x, str)]
    drift = None
    if len(names) != len(v):
        drift = ("%d of %d entries in `%s` are not strings"
                 % (len(v) - len(names), len(v), field))
    declared = nd.get(count_field)
    if drift is None and isinstance(declared, int) and declared != len(names):
        drift = ("`%s` says %d, %d name(s) were exported"
                 % (count_field, declared, len(names)))
    return {"measured": True, "names": names, "drift": drift}


def render_ndi_required_names(nd, out, indent="      "):
    """Render one corpus's identity lists. Absent is NOT empty."""
    p = lambda s="": out.append(s)
    p("%sIDENTITIES -- WHICH divergences this corpus actually exercised."
      % indent)
    for field, count_field, label in NDI_REQUIRED_NAME_FIELDS:
        m = ndi_required_names(nd, field, count_field)
        if not m["measured"]:
            p("%s    NAMES NOT MEASURED -- %s." % (indent, m["why"]))
            p("%s    No list is printed and this corpus contributes NOTHING"
              % indent)
            p("%s    to the union below. An absent list is not an empty one."
              % indent)
            continue
        names = m["names"]
        if m["drift"]:
            p("%s    *** THE LIST AND ITS COUNT DISAGREE: %s. One of the two"
              % (indent, m["drift"]))
            p("%s    *** is wrong; do not take the shorter as the answer."
              % indent)
        if not names:
            p("%s    0 %s seen. This is a MEASURED zero -- read it with the"
              % (indent, label))
            p("%s      note above, which says whether the counter could fire "
              "at all." % indent)
            continue
        p("%s    %d %s:" % (indent, len(names), label))
        for n in names:
            p("%s        %s" % (indent, n))


def ndi_required(r):
    """Read one report's NDI-required block, or say why it cannot be read.

    Four NOT-MEASURED conditions, each distinct from a zero and from each
    other -- the same discipline the epoch-association reader applies, for the
    same reason:

      absent          the report predates the counter. NOT rendered as zeros.
      malformed       the key is there and is not an object.
      inspected 0     silentLoss looked at nothing; every count is vacuous.
      all unreadable  it was handed documents and could parse none.

    A FIFTH condition is NOT a not-measured -- it is measured and vacuous, and
    it is handled by the renderer rather than here:
    `classes_carrying_the_marker == 0` means the SCHEMA WAS NEVER STAMPED, so
    the zero is a property of the build and not of the data. That is the
    demo_ndi failure shape (a query against a string the schema has never
    contained), and it prints as a warning rather than as a clean result.
    """
    sl = r.get("silent_loss") or {}
    if not isinstance(sl, dict):
        return {"measured": False,
                "why": "the silent_loss field is malformed (%s)"
                       % type(sl).__name__}
    if "audit_failed" in sl:
        return {"measured": False,
                "why": "the silent-loss audit FAILED (%s)" % sl["audit_failed"]}
    nd = sl.get("ndi_required_denominator")
    if nd is None:
        return {"measured": False,
                "why": "this report carries no ndi_required_denominator block "
                       "-- the counter was not wired into the run that "
                       "produced it"}
    if not isinstance(nd, dict):
        return {"measured": False,
                "why": "the ndi_required_denominator block is malformed (%s)"
                       % type(nd).__name__}
    inspected = nd.get("docs_inspected")
    if not isinstance(inspected, int) or inspected <= 0:
        return {"measured": False, "block": nd,
                "why": "it inspected %s document(s)" % inspected}
    unreadable = nd.get("docs_unreadable")
    if isinstance(unreadable, int) and unreadable >= inspected:
        return {"measured": False, "block": nd,
                "why": "all %s document(s) handed to it were unreadable"
                       % inspected}
    return {"measured": True, "block": nd, "inspected": inspected}


def render_ndi_required(r, out):
    """Render one corpus's NDI-required block. Denominator first."""
    p = lambda s="": out.append(s)
    sl = r.get("silent_loss") if isinstance(r.get("silent_loss"), dict) else {}

    p("  EDGES NDI REQUIRES AND V_eta DOES NOT (report-only, a SEPARATE")
    p("  bucket -- never add this to the empty-required-edge count above)")
    m = ndi_required(r)
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed for this corpus. A corpus that could not")
        p("      be measured and a corpus that measured a ZERO are different")
        p("      facts and must not print identically.")
        return
    nd = m["block"]
    p("      DENOMINATOR: %s document(s) inspected, %s unreadable"
      % (nd.get("docs_inspected", "?"), nd.get("docs_unreadable", "?")))
    # THE KEY IT FOLLOWED, printed as data. Everything else here is
    # schema-driven; this string is not, so if the build stops stamping it the
    # counts all go to zero and the block would otherwise read clean.
    p("      FOLLOWED: schema key `%s` (stamped at build time from NDI's own "
      "schema documents)" % nd.get("marker_key", "?"))
    _ea_rows(nd, NDI_REQUIRED_DENOMINATOR, out)
    if nd.get("classes_carrying_the_marker") == 0:
        p("      *** NO CLASS IN THIS BATCH CARRIES THE MARKER AT ALL. The")
        p("      *** schema was not stamped, or the key was renamed. Every")
        p("      *** count above is a property of the query, NOT a finding")
        p("      *** that V_eta and NDI agree.")
    elif nd.get("relaxed_edges_declared") == 0:
        p("      *** NO CLASS DECLARES AN EDGE NDI REQUIRES AND V_eta")
        p("      *** RELAXES, so the counter could not fire. The zero means")
        p("      *** 'untested', not 'clean'.")
    # The identities BEFORE the empty-edge rows: these describe the
    # denominator (what was looked at), the rows below describe the finding.
    render_ndi_required_names(nd, out)
    p("      %s empty NDI-required edge(s), V_eta-optional"
      % sl.get("ndi_required_dependency_count", "?"))
    for e in aslist(sl.get("ndi_required_dependency"))[:15]:
        p("      %8s  %s.%s" % (e.get("count", "?"), e.get("class_name", "?"),
                                e.get("edge_name", "?")))


def rollup_ndi_required(reports, out):
    """Cross-corpus NDI-required rollup. Denominator first, unmeasured NAMED.

    Kept as its own block and its own totals for the reason stated above: this
    number and the empty-required-edge number are different facts, and a reader
    who adds them gets a figure that describes nothing. The rollup exists at
    all because the number that gets quoted is the total, and a total
    recomputed by hand from six blocks goes stale silently -- 562,422 stood in
    CLAUDE.md for a while and was the six corpora with one `migrated_count`
    substituted for an `inspected`.
    """
    p = lambda s="": out.append(s)

    measured, unmeasured = [], []
    totals = {}
    rows = {}
    unstamped = []
    # field -> {name: [corpora it was seen in]} and field -> [corpora with no
    # list at all]. Kept per field rather than merged, because the class union
    # and the pair union answer different questions and a corpus can only be
    # missing both together today -- but a future report that carries one and
    # not the other must not silently borrow the other's denominator.
    unions = dict((f, {}) for f, _c, _l in NDI_REQUIRED_NAME_FIELDS)
    union_missing = dict((f, []) for f, _c, _l in NDI_REQUIRED_NAME_FIELDS)
    union_carried = dict((f, []) for f, _c, _l in NDI_REQUIRED_NAME_FIELDS)
    union_drift = dict((f, []) for f, _c, _l in NDI_REQUIRED_NAME_FIELDS)
    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        m = ndi_required(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        nd = m["block"]
        for field, count_field, _label in NDI_REQUIRED_NAME_FIELDS:
            n = ndi_required_names(nd, field, count_field)
            if not n["measured"]:
                union_missing[field].append("%s (%s)" % (name, n["why"]))
                continue
            union_carried[field].append(name)
            if n["drift"]:
                union_drift[field].append("%s: %s" % (name, n["drift"]))
            for item in n["names"]:
                unions[field].setdefault(item, []).append(name)
        for key, _label in NDI_REQUIRED_DENOMINATOR + [("docs_inspected", ""),
                                                       ("docs_unreadable", "")]:
            if key in nd:
                try:
                    totals[key] = totals.get(key, 0) + int(nd[key] or 0)
                except (TypeError, ValueError):
                    pass
        if nd.get("classes_carrying_the_marker") == 0:
            unstamped.append(name)
        sl = r.get("silent_loss") or {}
        for e in aslist(sl.get("ndi_required_dependency")):
            key = "%s.%s" % (e.get("class_name", "?"), e.get("edge_name", "?"))
            rows[key] = rows.get(key, 0) + int(e.get("count") or 0)

    p("")
    p("  EDGES NDI REQUIRES AND V_eta DOES NOT -- REPORT ONLY, a SEPARATE")
    p("  bucket. DO NOT ADD THIS TO 'EMPTY REQUIRED EDGES' ABOVE: that one is")
    p("  'an edge OUR schema requires is blank' and is what the armed gate")
    p("  keys on; this one is 'an edge NDI requires is blank while we permit")
    p("  it', which no gate sees and which ranks planning work.")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable block, "
      "%d did not; %d document(s) inspected in total"
      % (len(reports), len(measured), len(unmeasured),
         totals.get("docs_inspected", 0)))
    if unmeasured:
        p("      *** NOT MEASURED in: %s" % ", ".join(unmeasured))
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure.")
    if not measured:
        p("      (nothing to total -- no corpus contributed a readable block)")
        return
    if unstamped:
        p("      *** THE MARKER IS ABSENT FROM THE SCHEMA IN: %s."
          % ", ".join(unstamped))
        p("      *** Their zeros are a property of the build, not a finding.")
    _ea_rows(totals, NDI_REQUIRED_DENOMINATOR, out, indent="        ")
    total = sum(rows.values())
    p("      %d empty NDI-required edge(s) across %d row(s)" % (total, len(rows)))
    for key, n in sorted(rows.items(), key=lambda kv: (-kv[1], kv[0])):
        p("      %8d  %s" % (n, key))
    if not rows:
        p("      (none)")
    rollup_ndi_required_union(unions, union_carried, union_missing,
                              union_drift, len(measured), totals, out)


def rollup_ndi_required_union(unions, carried, missing, drift, n_measured,
                              totals, out):
    """THE UNION OF IDENTITIES SEEN ACROSS CORPORA -- the point of the export.

    The counts alone answer "how many of the schema's divergences did the
    sample exercise". Only the union answers WHICH, and only WHICH makes the
    COMPLEMENT nameable: a divergence that appears in no corpus is unmeasured
    on real data, which is neither clean nor dangerous, just unlooked-at.

    THE DIVERGENCE SET ITSELF IS NOT HERE AND MUST NOT BE. It is computed in
    DID-schema from the stamped schema; a copy in this repo would be a second
    copy to drift, and the drift would be invisible because both sides would
    print confidently. This block reports what was SEEN and says plainly that
    the comparison happens where the set lives.

    A corpus whose report predates the export is NAMED, never counted as
    having contributed an empty set -- the union would otherwise shrink toward
    a reassuring "nothing left to worry about" with each older report added.
    """
    p = lambda s="": out.append(s)
    p("      THE UNION OF IDENTITIES SEEN, over the corpora that carried them:")
    for field, count_field, label in NDI_REQUIRED_NAME_FIELDS:
        seen = unions.get(field) or {}
        got = carried.get(field) or []
        lost = missing.get(field) or []
        p("          DENOMINATOR: %d of %d readable block(s) carried `%s`; "
          "%d distinct %s in the union"
          % (len(got), n_measured, field, len(seen), label))
        for d in drift.get(field) or []:
            p("          *** LIST/COUNT DISAGREEMENT in %s -- the union may be "
              "short." % d)
        if lost:
            p("          *** NAMES NOT MEASURED in: %s." % ", ".join(lost))
            p("          *** Not summed and not treated as an empty set. The")
            p("          *** union below is over %d corpus report(s), not %d."
              % (len(got), n_measured))
        if not got:
            p("          *** NO REPORT CARRIED `%s`. There is nothing to union."
              % field)
            p("          *** This is NOT 'no %s were seen'." % label)
            continue
        if not seen:
            p("          (empty union -- every corpus that carried the list")
            p("           exported none. A MEASURED zero.)")
            continue
        for item in sorted(seen):
            p("          %-58s seen in: %s"
              % (item, ", ".join(sorted(set(seen[item])))))
        # THE SUMMED COUNT IS NOT THE DISTINCT COUNT, and the summed one is
        # what has been quoted. `_ea_rows` above prints the ROLLUP total for
        # `relaxed_edges_declared`, which adds six per-corpus DISTINCT counts
        # together -- so a pair that occurs in three corpora contributes 3.
        # The union size is the cross-corpus distinct figure, and it is the one
        # to subtract from the schema-side divergence set. When the two differ
        # the difference is overlap between corpora, and saying so is cheaper
        # than letting a reader assume the larger number is the answer.
        summed = totals.get(count_field)
        if isinstance(summed, int) and summed != len(seen):
            p("          *** `%s` sums to %d across the rollup; the union is"
              % (count_field, summed))
            p("          *** %d. The rollup total ADDS per-corpus distinct"
              % len(seen))
            p("          *** counts, so overlap between corpora is counted")
            p("          *** more than once. %d is the distinct figure to"
              % len(seen))
            p("          *** compare against the schema-side set%s."
              % (" -- and it is a LOWER BOUND, since not every report "
                 "carried names" if lost else ""))
    p("      *** THIS IS WHAT THE SAMPLE EXERCISED, NOT WHAT EXISTS. The set of")
    p("      *** NDI-required / V_eta-optional divergences is computed in")
    p("      *** DID-schema from the stamped schema and is deliberately NOT")
    p("      *** duplicated here. Subtract the union above from that set: the")
    p("      *** remainder is UNMEASURED on real data -- not clean, unlooked-at.")


# --- THE EDGE-ARITY CENSUS: HOW MANY DOCUMENTS CARRY A PLURAL EDGE? ---------
#
# The question this renders had NO ANSWER anywhere and was being written down as
# UNMEASURED. Three counters could have answered it and each is out of reach:
# NDI's `blocked_plural_document_id` is in a pass the DID corpus harness never
# invokes; `ontologyRowSubjects` has no arity counter at all
# (`resolved_via_document_id_edge` counts resolutions, not members); and this
# file's own `docs_multi_member` is GATED on `referent_unique_by`, which
# DID-schema declares on exactly three families, all of them `time_reference_#`.
#
# `did2.validate.silentLoss`'s `edge_arity` block is gated on nothing: it reads
# the document's own `depends_on`. So the zero it prints is a fact about
# DOCUMENTS, and this renderer's job is to keep it that way -- which means
# saying, out loud, which of the several zeros it is.
EDGE_ARITY_DENOMINATOR = [
    # THE THREE DOCUMENT STATES, which partition docs_inspected exactly, for
    # the same reason they are printed together in the NDI-required block: the
    # middle one is the state that reads as clean when it is left out.
    ("docs_unclassifiable", "documents with no document_class (NOT looked at)"),
    ("docs_classified", "documents classified"),
    # OVERLAPS the three states above and is deliberately NOT summed with them.
    # A document that classified and then threw stays in `docs_classified`, so
    # the partition is exact; this is the separate fact that N of them did not
    # finish. Printed anyway, because a census that quietly gave up on part of
    # its batch and said nothing is the defect this whole file exists to remove.
    ("docs_errored", "  (overlaps: threw part-way, NOT a partition state)"),
    ("docs_with_depends_on", "documents carrying at least one edge"),
    ("docs_with_indexed_edge", "  of those, carrying an INDEXED `_<n>` edge"),
    ("docs_with_plural_family", "  of those, carrying a PLURAL family"),
    ("edges_examined", "depends_on entries examined"),
    ("edges_unnamed", "  with no usable name (dropped, and COUNTED)"),
    ("indexed_edges_examined", "  spelled `_<n>`"),
    ("pairs_examined", "(document, family) pairs examined"),
    ("pairs_plural", "  PLURAL (>1 member)  <-- the count"),
    ("families_seen", "distinct (class, family) pairs seen"),
    ("plural_families_seen", "  ever plural"),
    ("max_arity_seen", "largest arity seen anywhere"),
]

# The bucket labels, in the order they print. They match
# silentLoss/arityBucket, which names them in one place on the MATLAB side for
# the same reason: two spellings of '3+' would silently split one family's row.
EDGE_ARITY_BUCKETS = ("1", "2", "3+")


def edge_arity(r):
    """Read one report's edge-arity block, or say why it cannot be read.

    The same five conditions the NDI-required reader distinguishes, and they
    matter more here rather than less: this block exists to close a question
    currently recorded as UNMEASURED, so a report that could not be read must
    not contribute a reassuring zero to it.

      absent          the report predates the counter. NOT rendered as zeros.
      malformed       the key is there and is not an object.
      inspected 0     silentLoss looked at nothing; every count is vacuous.
      all unreadable  it was handed documents and could parse none.
    """
    sl = r.get("silent_loss") or {}
    if not isinstance(sl, dict):
        return {"measured": False,
                "why": "the silent_loss field is malformed (%s)"
                       % type(sl).__name__}
    if "audit_failed" in sl:
        return {"measured": False,
                "why": "the silent-loss audit FAILED (%s)" % sl["audit_failed"]}
    ea = sl.get("edge_arity")
    if ea is None:
        return {"measured": False,
                "why": "this report carries no edge_arity block -- the counter "
                       "was not wired into the run that produced it"}
    if not isinstance(ea, dict):
        return {"measured": False,
                "why": "the edge_arity block is malformed (%s)" % type(ea).__name__}
    inspected = ea.get("docs_inspected")
    if not isinstance(inspected, int) or inspected <= 0:
        return {"measured": False, "block": ea,
                "why": "it inspected %s document(s)" % inspected}
    unreadable = ea.get("docs_unreadable")
    if isinstance(unreadable, int) and unreadable >= inspected:
        return {"measured": False, "block": ea,
                "why": "all %s document(s) handed to it were unreadable"
                       % inspected}
    return {"measured": True, "block": ea, "inspected": inspected}


def edge_arity_pivot(rows):
    """Pivot {class, edge, arity, count} rows into one line per family.

    THE '1' ROWS ARE THE DENOMINATOR AND MUST PRINT BESIDE THE OTHERS. A
    family's plural count means nothing without the singular count on the same
    line: "12 documents carry two `document_id` edges" is a different fact
    depending on whether the family occurs 20 times or 76,766 times, and the
    two numbers arriving three screens apart is how the second one stops being
    read at all.

    Returns {"class.edge": {"1": n, "2": n, "3+": n, "total": n}}, plus a list
    of buckets seen that this renderer has no column for -- an unknown bucket is
    NAMED rather than dropped, because a dropped one takes documents with it.
    """
    table, unknown = {}, {}
    for row in aslist(rows):
        key = "%s.%s" % (row.get("class_name", "?"), row.get("edge_name", "?"))
        try:
            n = int(row.get("count") or 0)
        except (TypeError, ValueError):
            n = 0
        bucket = str(row.get("arity", "?"))
        cell = table.setdefault(key, dict((b, 0) for b in EDGE_ARITY_BUCKETS))
        cell["total"] = cell.get("total", 0) + n
        if bucket in cell:
            cell[bucket] += n
        else:
            unknown[bucket] = unknown.get(bucket, 0) + n
    return table, unknown


def _edge_arity_tables(ea, out, indent="      "):
    """The two row tables, shared by the per-corpus renderer and the rollup."""
    p = lambda s="": out.append(s)
    table, unknown = edge_arity_pivot(ea.get("arity_distribution")
                                      if isinstance(ea, dict) else None)
    for bucket, n in sorted(unknown.items()):
        p("%s*** BUCKET %r IS NOT ONE THIS DIGEST RENDERS -- %d document(s) in"
          % (indent, bucket, n))
        p("%s*** it are in no column below. The counter and the digest disagree"
          % indent)
        p("%s*** about the bucket names; fix that before reading the table."
          % indent)
    p("%sARITY DISTRIBUTION -- DOCUMENTS, per (class, family). The `1` column"
      % indent)
    p("%sIS the denominator for the two beside it:" % indent)
    if not table:
        p("%s    (no family in reach -- see the denominator above)" % indent)
    for key, cell in sorted(table.items(),
                            key=lambda kv: (-(kv[1]["2"] + kv[1]["3+"]),
                                            -kv[1]["total"], kv[0])):
        p("%s    %-46s  1: %-9d 2: %-7d 3+: %d"
          % (indent, key[:46], cell["1"], cell["2"], cell["3+"]))
    rows = aslist(ea.get("plural_by_family") if isinstance(ea, dict) else None)
    p("%sPLURAL FAMILIES -- documents carrying MORE THAN ONE member:" % indent)
    if not rows:
        p("%s    (none)" % indent)
    for row in rows[:25]:
        p("%s    %8s  %s.%s   (largest arity seen: %s)"
          % (indent, row.get("count", "?"), row.get("class_name", "?"),
             row.get("edge_name", "?"), row.get("max_arity", "?")))
    return table


def _edge_arity_verdict(ea, out, indent="      "):
    """Say WHICH zero this is. A bare 0 here has four different meanings."""
    p = lambda s="": out.append(s)
    pairs = ea.get("pairs_examined")
    plural = ea.get("pairs_plural")
    if ea.get("docs_with_depends_on") == 0:
        p("%s*** NO DOCUMENT IN REACH CARRIES AN EDGE AT ALL. The census could"
          % indent)
        p("%s*** not fire; the zero is 'untested', not 'clean'." % indent)
    elif pairs == 0:
        p("%s*** NO (document, family) PAIR WAS EXAMINED even though documents"
          % indent)
        p("%s*** carry edges. That is a defect in the counter, not a result."
          % indent)
    elif plural == 0:
        # A MEASURED zero, and the only one in this block that is. Said in as
        # many words, because every other zero the digest annotates is the
        # opposite and a reader who has learnt to distrust them would distrust
        # this one too.
        p("%s*** MEASURED ZERO: %s (document, family) pair(s) were examined and"
          % (indent, pairs))
        p("%s*** every one carried exactly ONE member. This is a RESULT, not an"
          % indent)
        p("%s*** 'untested'. It is still a statement about the corpora in hand"
          % indent)
        p("%s*** ONLY -- the corpora are a sample of datasets, not the universe."
          % indent)
    if ea.get("docs_with_indexed_edge") == 0 and ea.get("docs_with_depends_on"):
        p("%s*** NOT ONE `_<n>` EDGE APPEARED. NDI's writer uses the indexed"
          % indent)
        p("%s*** spelling ONLY for the plural case (tableDocMaker.m:289 vs"
          % indent)
        p("%s*** :291), so this is consistent with the plural count above --"
          % indent)
        p("%s*** and it is the independent way of seeing it." % indent)


def render_dose_ingredients(r, out):
    """The dose `ingredient_in_formulation` batch census (Jess Haley,
    2026-10-21 [dose per ingredient]). Denominator first; absent is NOT
    MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    di = r.get("dose_ingredients")
    if not isinstance(di, dict) or "audit_failed" in di:
        why = ("audit failed (%s)" % di.get("audit_failed")) if isinstance(di, dict) \
            else "this report carries no dose_ingredients block"
        p("    dose ingredient_in_formulation: NOT MEASURED -- %s" % why)
        return
    p("    dose ingredient_in_formulation: %s doc(s) inspected, %s dose(s) "
      "(%s with ingredient_id), %s formulation not in batch (not checked), "
      "%s checked, %s violation(s)"
      % (di.get("docs_inspected", "?"), di.get("doses_inspected", "?"),
         di.get("doses_with_ingredients", "?"), di.get("formulation_not_in_batch", "?"),
         di.get("doses_checked", "?"), di.get("violations", "?")))
    ex = di.get("violation_examples") or []
    if isinstance(ex, dict):
        ex = [ex]
    for e in ex:
        p("      %s: %s" % (e.get("id", "?"), e.get("message", "?")))


def render_relation_endpoints(r, out):
    """The relation endpoint types census (VH-Lab/DID-matlab#642), REPORT-ONLY:
    every directed and undirected relation's child and parent (or relata)
    checked against its did-schema relation_bindings row. Denominator first,
    then the violations by relation term and type pair; an absent block is NOT
    MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    re_ = r.get("relation_endpoints")
    if not isinstance(re_, dict) or "audit_failed" in re_:
        why = ("audit failed (%s)" % re_.get("audit_failed")) if isinstance(re_, dict) \
            else "this report carries no relation_endpoints block"
        p("    relation endpoint types (REPORT-ONLY): NOT MEASURED -- %s" % why)
        return
    p("    relation endpoint types (REPORT-ONLY): %s doc(s) inspected, %s relation(s): "
      "%s no registry row, %s unconstrained, %s endpoint not in batch (not checked), "
      "%s conforming, %s VIOLATING"
      % (re_.get("docs_inspected", "?"), re_.get("relations_inspected", "?"),
         re_.get("relations_without_row", "?"), re_.get("relations_unconstrained", "?"),
         re_.get("relations_endpoint_missing", "?"), re_.get("relations_conforming", "?"),
         re_.get("relations_violating", "?")))
    if re_.get("registry_unavailable"):
        p("      registry UNAVAILABLE: every relation count above is NOT MEASURED")
    rows = re_.get("by_relation_type_pair") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        p("      %6s  %s \"%s\"  %s  (allowed %s)"
          % (row.get("count", "?"), row.get("relation_node", "?"),
             row.get("relation_name", "?"), row.get("type_pair", "?"),
             row.get("allowed", "?")))
    rows = re_.get("without_row_terms") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        p("      %6s  no row: %s %s \"%s\""
          % (row.get("count", "?"), row.get("class", "?"),
             row.get("relation_node", "?"), row.get("relation_name", "?")))


def rig_file_patterns(r):
    """(block, why): the report's `rig_file_patterns` block, or (None, why it
    cannot be read). Absent is NOT MEASURED, never a pass."""
    b = r.get("rig_file_patterns")
    if b is None:
        return None, "this report carries no rig_file_patterns block"
    if not isinstance(b, dict):
        return None, "the rig_file_patterns block is malformed (%s)" % type(b).__name__
    return b, None


def rig_file_patterns_failed(b):
    """True when the block records a navigator whose translated patterns do
    not select v1's files and epochs, or a check that did not run."""
    if b.get("audit_failed"):
        return True
    failed = _int_or_none(b.get("failed"))
    return failed is None or failed > 0


def render_rig_file_patterns(r, out):
    """The rig file pattern check, per corpus: denominators first (navigators,
    ingested epochs), then each navigator that is not equal."""
    p = out.append if isinstance(out, list) else out
    b, why = rig_file_patterns(r)
    if b is None:
        p("    rig file pattern check: NOT MEASURED -- %s" % why)
        return
    p("    rig file pattern check ([one defined file pattern syntax], [epochs are "
      "equal stems]): %s navigator(s), %s ingested epoch(s): %s equal, %s DIFFERENT, "
      "%s NOT TRANSLATED, %s not measured; epochs %s equal, %s v1-only, %s v2-only"
      % (b.get("navigators", "?"), b.get("ingested_epochs", "?"), b.get("equal", "?"),
         b.get("different", "?"), b.get("not_translated", "?"), b.get("not_measured", "?"),
         b.get("epochs_equal", "?"), b.get("epochs_v1_only", "?"),
         b.get("epochs_v2_only", "?")))
    if b.get("audit_failed"):
        p("      *** THE CHECK FAILED TO RUN: %s" % b.get("audit_failed"))
    if b.get("navigators") == 0:
        p("      (no navigator: the check is vacuous, not clean)")
    rows = b.get("rows") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        if not isinstance(row, dict) or row.get("status") == "equal":
            continue
        p("      %-14s %s %s (%s): v1 epochs %s, v2 epochs %s, equal %s, v1-only %s, "
          "v2-only %s %s" % (row.get("status"), row.get("rig"), row.get("navigator_id"),
                             row.get("navigator_class"), row.get("ingested_epochs"),
                             row.get("v2_epochs"), row.get("equal_epochs"),
                             row.get("v1_only"), row.get("v2_only"), row.get("reason") or ""))
    if rig_file_patterns_failed(b):
        p("      *** FAILED: a translated pattern selects a different file or epoch set")


def rollup_rig_file_patterns(reports, out):
    """Cross-corpus sums, the corpora with no block named; returns findings
    (the corpora whose check failed)."""
    p = out.append
    found, absent, failing = [], [], []
    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        b, _why = rig_file_patterns(r)
        if b is None:
            absent.append(name)
            continue
        found.append(b)
        if rig_file_patterns_failed(b):
            failing.append(name)
    keys = ("navigators", "ingested_epochs", "equal", "different", "not_translated",
            "not_measured", "epochs_equal", "epochs_v1_only", "epochs_v2_only")
    tot = dict((k, sum(_int_or_none(b.get(k)) or 0 for b in found)) for k in keys)
    p("")
    p("  RIG FILE PATTERN CHECK, CROSS-CORPUS (%d corpus report(s))" % len(reports))
    p("      DENOMINATOR: %d report(s) carry the block, %d do not%s"
      % (len(found), len(absent), (" (NOT MEASURED: %s)" % ", ".join(absent)) if absent else ""))
    p("      %(navigators)d navigator(s), %(ingested_epochs)d ingested epoch(s): "
      "%(equal)d equal, %(different)d DIFFERENT, %(not_translated)d NOT TRANSLATED, "
      "%(not_measured)d not measured; epochs %(epochs_equal)d equal, "
      "%(epochs_v1_only)d v1-only, %(epochs_v2_only)d v2-only" % tot)
    if failing:
        p("      *** FAILED in: %s" % ", ".join(failing))
    return failing


def render_relation_terms(r, out):
    """Relation terms outside the bound set (did-schema
    did_v2_go_forward_class_audit.md [relation binding required], Jess Haley,
    2026-12-11): every directed and undirected relation's `relation` term
    against the set generated from that class's relation_bindings rows, as a
    required binding would check it. REPORT-ONLY. Denominator first, then the
    terms outside the set; an absent block is NOT MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    rt = r.get("relation_terms")
    if not isinstance(rt, dict) or "audit_failed" in rt:
        why = ("audit failed (%s)" % rt.get("audit_failed")) if isinstance(rt, dict) \
            else "this report carries no relation_terms block"
        p("    relation terms outside the bound set (REPORT-ONLY): NOT MEASURED -- %s" % why)
        return
    p("    relation terms outside the bound set (REPORT-ONLY): %s doc(s) inspected, "
      "%s relation(s): %s conforming, %s OUTSIDE THE SET, %s MISSING, "
      "%s value unreadable, %s not measured (sets: %s directed, %s undirected)"
      % (rt.get("docs_inspected", "?"), rt.get("relations_inspected", "?"),
         rt.get("relations_conforming", "?"), rt.get("relations_outside_set", "?"),
         rt.get("relations_missing", "?"), rt.get("relations_value_unreadable", "?"),
         rt.get("relations_not_measured", "?"), rt.get("set_size_directed", "?"),
         rt.get("set_size_undirected", "?")))
    if rt.get("registry_unavailable"):
        p("      registry UNAVAILABLE: every relation count above is NOT MEASURED")
    if rt.get("relations_inspected") == 0:
        p("      (no relation inspected: the count is vacuous, not clean)")
    rows = rt.get("outside_by_term") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        ex = row.get("example_ids") or []
        if isinstance(ex, str):
            ex = [ex]
        p("      %6s  outside: %s %s \"%s\"  e.g. %s"
          % (row.get("count", "?"), row.get("class", "?"),
             row.get("relation_node", "?"), row.get("relation_name", "?"),
             ", ".join(ex)))
    ex = rt.get("missing_example_ids") or []
    if isinstance(ex, str):
        ex = [ex]
    if ex:
        p("      missing, e.g. %s" % ", ".join(ex))


def render_dimension_terms(r, out):
    """Pass 1's count of dimensions whose term has no node (Jess Haley,
    2026-10-22 [covariate details], answer "B" to 5.4): it is what moves
    dimension terms from `preferred` to `required` (OPEN_WORK #129).
    Denominators first (documents inspected, dimensions written); an absent
    block is NOT MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    d = r.get("dimension_terms")
    if not isinstance(d, dict):
        p("    dimension terms with no node: NOT MEASURED -- this report carries "
          "no dimension_terms block")
        return
    p("    dimension terms with no node: %s doc(s) inspected, %s dimension(s) "
      "written, %s without a node"
      % (d.get("documents_inspected", "?"), d.get("dimensions_written", "?"),
         d.get("without_node", "?")))
    if d.get("dimensions_written") == 0:
        p("      (no dimension written: the count is vacuous, not clean)")
    rows = d.get("by_class") or {}
    for cls in sorted(rows):
        row = rows[cls] if isinstance(rows[cls], dict) else {}
        p("      %-40s %6s of %6s without a node"
          % (cls, row.get("without_node", "?"), row.get("dimensions_written", "?")))


def render_unnamed_rigs(r, out):
    """[unnamed rig is malformed] (Jess Haley, 2026-11-26, did-schema
    docs/plans/did_v2_standing_wiring_plan.md): a v1 daqsystem with no name
    is malformed, carried unchanged as v1, and named. The denominator (the v1
    daqsystems pass 1 routed to their migrator) first; an absent block is NOT
    MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    u = r.get("unnamed_rigs")
    if not isinstance(u, dict):
        p("    rigs with no name (malformed): NOT MEASURED -- this report "
          "carries no unnamed_rigs block")
        return
    p("    rigs (v1 daqsystem): %s inspected -> %s converted, %s carried as "
      "v1, %s quarantined; %s MALFORMED (no name), carried as v1"
      % (u.get("daqsystems_inspected", "?"), u.get("converted", "?"),
         u.get("carried_as_v1", "?"), u.get("quarantined", "?"),
         u.get("unnamed_carried_malformed", "?")))
    if u.get("daqsystems_inspected") == 0:
        p("      (no daqsystem inspected: the count is vacuous, not clean)")
    rows = u.get("malformed") or []
    if isinstance(rows, str):
        rows = [rows]
    for row in rows:
        p("      MALFORMED: %s" % row)


def render_stimulus_control_edges(r, out):
    """The v1 `stimulus_control_id` edges dropped by [control as covariate]
    (Jess Haley, 2026-10-22 [covariate rules named], answer "A" to 6.4), of
    the response documents converted. Absent is NOT MEASURED (no response
    migrator ran), never 0 of 0."""
    p = out.append if isinstance(out, list) else out
    e = r.get("stimulus_control_id_edges")
    if not isinstance(e, dict):
        p("    stimulus_control_id edges dropped: NOT MEASURED -- this report "
          "carries no stimulus_control_id_edges block")
        return
    p("    stimulus_control_id edges dropped: %s of %s converted stimulus "
      "response document(s)"
      % (e.get("edges_dropped", "?"), e.get("response_documents_converted", "?")))
    rows = e.get("by_class") or {}
    for cls in sorted(rows):
        p("      %-40s %6s converted" % (cls, rows[cls]))


# Carry register rows whose pass-1 carries a later batch pass re-runs and
# folds: row -> (report field, the pass, seen, folded, withheld counters, the
# v1 class). The carried_as_v1 block counts PASS-1 migration notes, so a row
# here would otherwise read as carried in the shipped batch when the batch
# pass converted it (did2.convert.epochMint re-runs syncrule_mapping with the
# endpoint edges stamped: DID-matlab "Test code" run 48534501830, Dab and B,
# 2484 notes on carry-036 and 2484 FOLDED to clock_alignment, 0 WITHHELD).
BATCH_FOLDED_ROWS = {
    "carry-036": ("epoch_mint", "did2.convert.epochMint", "syncrule_seen",
                  "syncrule_folds_emitted", "syncrule_folds_withheld",
                  "syncrule_mapping"),
}

# A later pass that takes some of a row's FOLDED documents out of the batch:
# row -> (report field, the pass, counter, what became of them). Since
# [a clock fact has one home] (Jess Haley, 2026-12-19; VH-Lab/DID-matlab#707)
# did2.convert.resolveClockAlignment lists a shared recording file
# alignment's v1 syncrule_mapping as not migrated, so B's 2484 carry-036
# mappings are FOLDED and then leave the batch (DID-matlab corpus run
# 50704017720). The split says where they end up; the pass-1 count stays.
BATCH_FOLDED_THEN = {
    "carry-036": ("clock_alignment_fold", "did2.convert.resolveClockAlignment",
                  "clock_alignments_shared_file_not_migrated",
                  "NOT MIGRATED ([a clock fact has one home]: the shared "
                  "recording file relation states it)"),
}


def render_carry_register_rows(r, out):
    """Carries by carry register row (practice (d) of [migration reliability
    practices], Jess Haley, 2026-10-26; [carry register]): the v1 documents
    the generic stage carried whole as v1 in PASS 1 (the denominator, first),
    how many of their notes cite a did-schema carry register row and how many
    cite none, then the count per row id (a note citing two rows counts under
    each). Absent is NOT MEASURED (the report predates the block, or no
    migration notes were collected), never 0.

    A row a batch pass re-runs and folds (BATCH_FOLDED_ROWS) is also split:
    how many the pass FOLDED and WITHHELD, and so how many are still carried
    in the shipped batch. Pass-1 carried and batch folded are reported
    separately, never summed. With no readable counters for that pass the
    split is NOT MEASURED."""
    p = out.append if isinstance(out, list) else out
    e = r.get("carried_as_v1")
    if not isinstance(e, dict):
        p("    carried as v1 by carry register row: NOT MEASURED -- this report "
          "carries no carried_as_v1 block")
        return

    def n(key):
        v = e.get(key)
        return v if isinstance(v, int) and not isinstance(v, bool) else None

    def s(v):
        return "?" if v is None else str(v)

    total, cited, uncited = n("notes"), n("notes_citing_a_row"), n("notes_citing_no_row")
    p("    carried as v1 by carry register row: %s carried document(s) in pass 1 "
      "(migration notes; a batch pass may fold some, split below); "
      "citing a row %s; citing no row %s" % (s(total), s(cited), s(uncited)))
    if None not in (total, cited, uncited) and cited + uncited != total:
        p("      *** the parts (%d) do not add up to the denominator (%d)"
          % (cited + uncited, total))
    rows = [x for x in aslist(e.get("register_rows")) if isinstance(x, str)]
    counts = aslist(e.get("register_row_counts"))
    if len(rows) != len(counts):
        p("      *** %d row id(s) but %d count(s): the per-row table is not "
          "readable" % (len(rows), len(counts)))
        return
    for row, c in zip(rows, counts):
        p("      %-40s %6s" % (row, c))
        if row in BATCH_FOLDED_ROWS:
            p(_batch_fold_split(r, row, c))


def _batch_fold_split(r, row, carried):
    """One line under a BATCH_FOLDED_ROWS row: the pass-1 count, then what
    the batch pass folded and withheld, kept apart."""
    field, fn, seen_k, folded_k, withheld_k, cls = BATCH_FOLDED_ROWS[row]
    rep = r.get(field)

    def num(k):
        v = rep.get(k) if isinstance(rep, dict) else None
        return v if isinstance(v, int) and not isinstance(v, bool) else None

    seen, folded, withheld = num(seen_k), num(folded_k), num(withheld_k)
    head = "        %s: %s %s carried in pass 1; " % (row, carried, cls)
    if None in (seen, folded, withheld):
        return head + ("batch fold by %s NOT MEASURED -- no readable %s "
                       "counters in this report" % (fn, field))
    line = head + ("%s: %d seen, %d FOLDED, %d WITHHELD"
                   % (fn, seen, folded, withheld))
    if row in BATCH_FOLDED_THEN:
        tfield, tfn, tk, what = BATCH_FOLDED_THEN[row]
        trep = r.get(tfield)
        tv = trep.get(tk) if isinstance(trep, dict) else None
        if isinstance(tv, int) and not isinstance(tv, bool):
            line += "; then %s: %d of the folded %s" % (tfn, tv, what)
        else:
            line += "; then %s: NOT MEASURED -- no readable %s.%s" % (tfn, tfield, tk)
    if isinstance(carried, int) and not isinstance(carried, bool):
        line += ("; still carried in the shipped batch: %d"
                 % max(carried - folded, 0))
    return line


def render_do_filter_contradictions(r, out):
    """[a filter step's presence is the do_filter record] (Decided by Jess
    Haley, 2026-12-02, did-schema did_v2_go_forward_class_audit.md): a spike
    extraction settings document whose do_filter contradicts its filter_type
    (0 with a filter type, 1 with none) is carried whole as v1 under
    carry-189 (malformed). Of the documents carried as v1 (the denominator,
    first), how many cite carry-189. Read from the carried_as_v1 block's
    per-row counts; a readable block not listing the row is a measured 0.
    Absent, or a per-row table that is not readable, is NOT MEASURED."""
    p = out.append if isinstance(out, list) else out
    label = "do_filter contradicting filter_type, carried as v1 (carry-189)"
    e = r.get("carried_as_v1")
    if not isinstance(e, dict):
        p("    %s: NOT MEASURED -- this report carries no carried_as_v1 block" % label)
        return
    total = e.get("notes")
    rows = [x for x in aslist(e.get("register_rows")) if isinstance(x, str)]
    counts = aslist(e.get("register_row_counts"))
    if not isinstance(total, int) or isinstance(total, bool) or len(rows) != len(counts):
        p("    %s: NOT MEASURED -- the carried_as_v1 block is not readable" % label)
        return
    n = dict(zip(rows, counts)).get("carry-189", 0)
    p("    %s: %s of %d carried document(s)" % (label, n, total))


def render_tuning_axis_naming(r, out):
    """[tuning label choices confirmed] (Decided by Jess Haley, 2026-11-17,
    did-schema docs/plans/did_v2_go_forward_class_audit.md): of the raw
    tuning curves folded (the denominator, first), how many had their axis
    named from v1 `independent_parameter` and how many from the v1 display
    label (no `independent_parameter`, one the name table does not hold, or
    a count that is not the number of columns). Absent, or a report that
    says not measured, is NOT MEASURED, never 0 of 0."""
    p = out.append if isinstance(out, list) else out
    e = r.get("tuning_axis_naming")
    if not isinstance(e, dict) or "not_measured" in e or "count_failed" in e:
        why = "this report carries no tuning_axis_naming block"
        if isinstance(e, dict):
            why = str(e.get("not_measured") or
                      ("the count failed: %s" % e.get("count_failed")))
        p("    tuning axis naming: NOT MEASURED -- %s" % why)
        return

    def n(key):
        v = e.get(key)
        if isinstance(v, float) and v.is_integer():
            v = int(v)
        return v if isinstance(v, int) and not isinstance(v, bool) else None

    def s(v):
        return "?" if v is None else str(v)

    total = n("curves_folded")
    varied, label = n("named_from_varied_parameter"), n("named_from_label")
    none_, table, count = (n("label_no_independent_parameter"),
                           n("label_not_in_name_table"), n("label_count_mismatch"))
    nodet, unread = n("no_detail"), n("unread")
    p("    tuning axis naming: %s folded raw tuning curve(s)" % s(total))
    p("      named from independent_parameter:  %6s" % s(varied))
    p("      named from the v1 label:           %6s  (no independent_parameter %s, "
      "not in the name table %s, count not the columns %s)"
      % (s(label), s(none_), s(table), s(count)))
    if nodet or unread:
        p("      no reason recorded %s; unread reason %s" % (s(nodet), s(unread)))
    parts = (varied, label, nodet or 0, unread or 0)
    if None not in (total,) + parts and sum(parts) != total:
        p("      *** the parts (%d) do not add up to the denominator (%d)"
          % (sum(parts), total))
    names = e.get("not_in_name_table") or []
    if isinstance(names, str):
        names = [names]
    counts = e.get("not_in_name_table_counts")
    if not isinstance(counts, list):
        counts = [] if counts is None else [counts]
    for k, name in enumerate(names):
        c = counts[k] if k < len(counts) else "?"
        if isinstance(c, float) and c.is_integer():
            c = int(c)
        p("      not in the name table: %-30s %6s" % (name, c))
    rows = e.get("by_class") or {}
    for cls in sorted(rows):
        p("      %-40s %6s folded" % (cls, rows[cls]))


def render_tuning_response_variable(r, out):
    """The tuning response variable (Jess Haley, 2026-10-22 [response
    variable], [dF/F as variable]; 2026-10-23 [unstated response variable]):
    of the tuning / contrast-sensitivity documents folded (the denominator,
    first), how many had `variable` set from v1 `response_units`, and how
    many got the general term EMPTY:0000398 "neural response" because the
    source was empty or its spelling unrecognised. Absent is NOT MEASURED (no
    tuning migrator ran), never 0 of 0."""
    p = out.append if isinstance(out, list) else out
    e = r.get("tuning_response_variable")
    if not isinstance(e, dict):
        p("    tuning response variable: NOT MEASURED -- this report carries "
          "no tuning_response_variable block")
        return

    def n(key):
        v = e.get(key)
        return v if isinstance(v, int) and not isinstance(v, bool) else None

    total = n("documents_folded")
    fr, dff = n("set_neural_firing_rate"), n("set_dff")
    ns, un = n("general_not_stated"), n("general_unrecognised")

    def s(v):
        return "?" if v is None else str(v)

    set_ = None if fr is None or dff is None else fr + dff
    gen = None if ns is None or un is None else ns + un
    p("    tuning response variable: %s folded tuning document(s)" % s(total))
    p("      set from response_units:           %6s  (neural firing rate %s, dF/F %s)"
      % (s(set_), s(fr), s(dff)))
    p("      general term \"neural response\":    %6s  (source empty %s, "
      "spelling unrecognised %s)" % (s(gen), s(ns), s(un)))
    if None not in (total, set_, gen) and set_ + gen != total:
        p("      *** the parts (%d) do not add up to the denominator (%d)"
          % (set_ + gen, total))
    sp = e.get("unrecognised_spellings")
    if isinstance(sp, str):
        sp = [sp]
    if sp:
        p("      unrecognised spellings: %s" % ", ".join(str(x) for x in sp))
    rows = e.get("by_class") or {}
    for cls in sorted(rows):
        p("      %-40s %6s folded" % (cls, rows[cls]))


def render_entity_requires(r, out):
    """The entity-type `requires` census, REPORT-ONLY (Jess Haley, 2026-10-21,
    "b"): per entity type and required field, entities inspected and missing.
    Denominator first; an absent block is NOT MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    er = r.get("entity_requires")
    if er is None:
        p("    entity requires (REPORT-ONLY): NOT MEASURED -- this report carries "
          "no entity_requires block")
        return
    if not isinstance(er, dict) or "audit_failed" in er:
        why = er.get("audit_failed") if isinstance(er, dict) else type(er).__name__
        p("    entity requires (REPORT-ONLY): NOT MEASURED -- audit failed (%s)" % why)
        return
    p("    entity requires (REPORT-ONLY): %s doc(s) inspected, %s entity(ies) "
      "(%s untyped, %s of a type with no registry row); %s missing"
      % (er.get("docs_inspected", "?"), er.get("entities_inspected", "?"),
         er.get("entities_untyped", "?"), er.get("entities_type_without_row", "?"),
         er.get("missing_total", "?")))
    if er.get("registry_unavailable"):
        p("      registry UNAVAILABLE: every count above is NOT MEASURED")
    rows = er.get("by_type_field") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        p("      %-14s %-18s inspected %6s  missing %6s"
          % (row.get("entity_type", "?"), row.get("field", "?"),
             row.get("inspected", "?"), row.get("missing", "?")))


def render_kind_statements(r, out):
    """The kind-statement census, REPORT-ONLY ([kind-defining statements],
    Jess Haley, 2026-12-27; VH-Lab/DID-matlab#747): per kind row, the
    entities of its type inspected and those with no kind statement, then
    the first ids. A warning, never a failure. Denominator first; an absent
    block, a failed audit or no kind row read is NOT MEASURED, never a zero."""
    p = out.append if isinstance(out, list) else out
    ks = r.get("kind_statements")
    if ks is None:
        p("    kind statements (REPORT-ONLY): NOT MEASURED -- this report carries "
          "no kind_statements block")
        return
    if not isinstance(ks, dict) or "audit_failed" in ks:
        why = ks.get("audit_failed") if isinstance(ks, dict) else type(ks).__name__
        p("    kind statements (REPORT-ONLY): NOT MEASURED -- audit failed (%s)" % why)
        return
    if ks.get("registry_unavailable"):
        p("    kind statements (REPORT-ONLY): NOT MEASURED -- no kind row read "
          "(%s doc(s) inspected, %s registry row(s) read)"
          % (ks.get("docs_inspected", "?"), ks.get("registry_rows", "?")))
        return
    p("    kind statements (REPORT-ONLY): %s doc(s) inspected, %s entity(ies), "
      "%s assertion(s); %s kind row(s) (%s); %s entity(ies) of a kind-defined "
      "type, %s with no kind statement"
      % (ks.get("docs_inspected", "?"), ks.get("entities_inspected", "?"),
         ks.get("assertions_inspected", "?"), ks.get("kind_rows", "?"),
         ks.get("flag", "?"), ks.get("kind_defined", "?"),
         ks.get("missing_total", "?")))
    rows = ks.get("by_type") or []
    if isinstance(rows, dict):
        rows = [rows]
    for row in rows:
        var = row.get("variable") or {}
        p("      %-10s %-16s inspected %6s  missing %6s"
          % (row.get("entity_type", "?"), var.get("name", "?"),
             row.get("inspected", "?"), row.get("missing", "?")))
    for row in rows:
        ids = row.get("missing_ids") or []
        if isinstance(ids, str):
            ids = [ids]
        var = row.get("variable") or {}
        for i in ids[:5]:
            p("        no %s: %s %s" % (var.get("name", "?"), row.get("entity_type", "?"), i))
        if len(ids) > 5:
            p("        ... and %d more (the corpus report lists every one)" % (len(ids) - 5))


def render_edge_arity(r, out):
    """Render one corpus's edge-arity block. Denominator first."""
    p = lambda s="": out.append(s)
    sl = r.get("silent_loss") if isinstance(r.get("silent_loss"), dict) else {}

    p("  EDGE ARITY -- HOW MANY DOCUMENTS CARRY A PLURAL EDGE (report-only,")
    p("  and UNGATED: it reads the document's own depends_on, never a schema")
    p("  declaration, because every other arity counter in this pipeline is")
    p("  gated and therefore silent about the families nobody declared)")
    m = edge_arity(r)
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed for this corpus. A corpus that could not")
        p("      be measured and a corpus that measured a ZERO are different")
        p("      facts and must not print identically.")
        return
    ea = m["block"]
    p("      DENOMINATOR: %s document(s) inspected, %s unreadable"
      % (ea.get("docs_inspected", "?"), ea.get("docs_unreadable", "?")))
    _ea_rows(ea, EDGE_ARITY_DENOMINATOR, out, indent="        ")
    # THE DRIFT CHECK, printed rather than assumed. The headline count and the
    # denominator's own `pairs_plural` are incremented on the same branch of the
    # same loop, so they cannot legitimately differ -- and this file has already
    # shipped an accumulator that was counted and never assigned, reporting 0 on
    # a document the detector had just flagged.
    headline = sl.get("edge_arity_plural_count")
    if isinstance(headline, int) and headline != ea.get("pairs_plural"):
        p("      *** `edge_arity_plural_count` is %s and `pairs_plural` is %s."
          % (headline, ea.get("pairs_plural")))
        p("      *** They are incremented on the same branch and cannot")
        p("      *** legitimately differ. Do not quote either until this is")
        p("      *** explained.")
    _edge_arity_verdict(ea, out)
    _edge_arity_tables(ea, out)


def rollup_edge_arity(reports, out):
    """Cross-corpus edge-arity rollup. Denominator first, unmeasured NAMED.

    Summed the way every other rollup here is summed, and for the reason the
    module docstring gives: the number that gets quoted is the total, and a
    total recomputed by hand from six blocks goes stale silently. `max_arity`
    is the one field NOT summed -- it is a maximum, and adding maxima would
    report an arity no document has.
    """
    p = lambda s="": out.append(s)

    measured, unmeasured = [], []
    totals = {}
    dist = {}
    plural_rows = {}
    plural_max = {}
    unknown_buckets = {}
    max_arity = 0
    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        m = edge_arity(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        ea = m["block"]
        for key, _label in EDGE_ARITY_DENOMINATOR + [("docs_inspected", ""),
                                                     ("docs_unreadable", "")]:
            if key == "max_arity_seen":
                continue
            if key in ea:
                try:
                    totals[key] = totals.get(key, 0) + int(ea[key] or 0)
                except (TypeError, ValueError):
                    pass
        try:
            max_arity = max(max_arity, int(ea.get("max_arity_seen") or 0))
        except (TypeError, ValueError):
            pass
        table, unknown = edge_arity_pivot(ea.get("arity_distribution"))
        for bucket, n in unknown.items():
            unknown_buckets[bucket] = unknown_buckets.get(bucket, 0) + n
        for key, cell in table.items():
            acc = dist.setdefault(key, dict((b, 0) for b in EDGE_ARITY_BUCKETS))
            acc["total"] = acc.get("total", 0) + cell.get("total", 0)
            for b in EDGE_ARITY_BUCKETS:
                acc[b] += cell.get(b, 0)
        for row in aslist(ea.get("plural_by_family")):
            key = "%s.%s" % (row.get("class_name", "?"),
                             row.get("edge_name", "?"))
            try:
                plural_rows[key] = plural_rows.get(key, 0) + int(row.get("count") or 0)
            except (TypeError, ValueError):
                pass
            try:
                plural_max[key] = max(plural_max.get(key, 0),
                                      int(row.get("max_arity") or 0))
            except (TypeError, ValueError):
                pass

    p("")
    p("  EDGE ARITY -- HOW MANY DOCUMENTS CARRY A PLURAL EDGE. REPORT ONLY,")
    p("  and UNGATED by construction: it reads each document's own depends_on.")
    p("  DO NOT read this as a violation count -- some families are MEANT to be")
    p("  plural. It is the answer to a question three other counters could not")
    p("  reach (NDI's pass never runs here, ontologyRowSubjects has no arity")
    p("  counter, and `docs_multi_member` is gated on `referent_unique_by`,")
    p("  which DID-schema declares on three families, all `time_reference_#`).")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable block, "
      "%d did not; %d document(s) inspected in total"
      % (len(reports), len(measured), len(unmeasured),
         totals.get("docs_inspected", 0)))
    if unmeasured:
        p("      *** NOT MEASURED in: %s" % ", ".join(unmeasured))
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure.")
    if not measured:
        p("      *** NOTHING TO TOTAL -- no corpus contributed a readable")
        p("      *** block. This is UNMEASURED. It is NOT '0 plural edges'.")
        return
    _ea_rows(totals, [(k, l) for k, l in EDGE_ARITY_DENOMINATOR
                      if k != "max_arity_seen"], out, indent="        ")
    p("        %10d  largest arity in ANY corpus (a MAXIMUM, never summed)"
      % max_arity)
    for bucket, n in sorted(unknown_buckets.items()):
        p("      *** BUCKET %r has no column here -- %d document(s) are in none"
          % (bucket, n))
    _edge_arity_verdict(totals, out)
    p("      ARITY DISTRIBUTION -- DOCUMENTS, per (class, family), summed. The")
    p("      `1` column IS the denominator for the two beside it:")
    if not dist:
        p("          (no family in reach across any corpus)")
    for key, cell in sorted(dist.items(),
                            key=lambda kv: (-(kv[1]["2"] + kv[1]["3+"]),
                                            -kv[1]["total"], kv[0])):
        p("          %-46s  1: %-9d 2: %-7d 3+: %d"
          % (key[:46], cell["1"], cell["2"], cell["3+"]))
    p("      PLURAL FAMILIES -- documents carrying MORE THAN ONE member:")
    if not plural_rows:
        p("          (none)")
    for key, n in sorted(plural_rows.items(), key=lambda kv: (-kv[1], kv[0])):
        p("          %8d  %-46s (largest arity: %d)"
          % (n, key[:46], plural_max.get(key, 0)))


# --- #52: HOW MANY TIME REFERENCES DOES ONE STATEMENT CARRY, AND WHAT SHAPE? -
#
# `did2.validate.timeReferenceFamilies` is the evidence for open item #52, where
# the record states plainly that MULTIPLE REFERENCES ON ONE STATEMENT ARE
# UNDEFINED IN MEANING until the `time_reference_#` edges are role-named. It
# runs in v1_to_v2 and writeCorpusReport persists it, and until this block
# landed it printed NOWHERE -- the write-only condition this whole file exists
# to remove, arriving for the seventh time.
#
# A SEPARATE BUCKET FROM silentLoss's `family_uniqueness_violation`, and the two
# must never be added or read as one number. That counter asks whether two
# members of one family BREAK the signed uniqueness rule. This one asks the
# prior, descriptive question the rule does not answer: how often does a family
# have more than one member, and what do those members look like relative to
# each other. A batch can satisfy uniqueness perfectly and be full of shapes
# nobody has decided the meaning of -- the instrument's own header says distinct
# clocks and distinct anchors are both "unique" and are not the same thing.
#
# READING ORDER IS PART OF THE CONTRACT: `headline`, then BOTH vacuity flags,
# and only then a count. It is enforced by the renderer's line order and by
# test_the_headline_and_both_verdicts_precede_every_count.

# The literal `trfUnresolvedKey()` returns. It is a ROW IN THE SHAPE TABLE and
# NOT A SHAPE: it is there so the table partitions `multi_slots_examined`,
# because a statement that could not be shaped must stay countable in the same
# place the shaped ones are or it drops out of the accounting into a silence.
# The renderer checks its statement total against `multi_slots_unresolved`, so
# if this string ever drifts from the MATLAB side the disagreement prints
# instead of the row quietly becoming an ordinary shape.
TRF_NOT_SHAPEABLE = "<NOT SHAPEABLE -- referent outside the batch>"

# The reference-census denominator, in the order the instrument's own header
# lists it. `docs_inspected` is printed by the headline above these rows and is
# deliberately not repeated here.
TRF_DENOMINATOR = [
    # The document states, which partition docs_inspected exactly. The two
    # "NOT looked at" arms are rendered as such: a document that parsed and was
    # never classified reads as clean when it is left out.
    ("docs_unreadable", "documents vBodies could not parse (NOT looked at)"),
    ("docs_unclassifiable", "documents with no document_class (NOT looked at)"),
    ("docs_classified", "documents classified"),
    ("docs_class_unresolved",
     "  classified, chain NOT in the schema cache (NOT looked at)"),
    ("docs_with_an_id", "DISTINCT document ids indexed -- the referent lookup"),
    ("docs_declaring_family",
     "documents whose chain declares a time-reference family"),
    ("docs_declaring_two_families",
     "  declaring TWO  <-- above 0 a slot is no longer a document"),
    ("slots_examined", "(document, family) SLOT(s) examined -- the unit below"),
    ("slots_with_no_member", "  declaring no numbered member at all"),
    ("slots_with_blank_members_only",
     "  every member present and BLANK (names no document)"),
    ("members_examined", "member(s) examined"),
    ("members_blank", "  blank -- the empty-required-edge census owns these"),
    ("statements_with_reference", "slot(s) carrying at least one POPULATED member"),
    ("statements_multi_reference",
     "  carrying TWO OR MORE  <-- the regime #52 exists to decide"),
]

# The shape-census denominator. Kept as its own list because it has its own
# vacuity verdict and its own way of reading zero.
TRF_SHAPE_DENOMINATOR = [
    ("multi_slots_examined", "multi-reference slot(s) reaching the shape pass"),
    ("multi_slots_shaped", "  shaped (every referent inside the batch)"),
    ("multi_slots_unresolved",
     "  NOT SHAPEABLE (a referent outside the batch)"),
    ("multi_members_examined", "member(s) in those slots"),
    ("multi_members_resolved", "  resolved to a document in the batch"),
    ("multi_members_unresolved", "  NOT in the batch"),
]


def _trf_wrap(text, indent, width=78):
    """Wrap one of the instrument's `_reason` sentences for a log.

    They run to ~250 characters because they are written to be read on their
    own, and an unwrapped one is a line nobody finishes.
    """
    lines = textwrap.wrap(str(text), width=max(20, width - len(indent)))
    return [indent + line for line in lines] or [indent + str(text)]


def time_reference_families(r):
    """Read one report's time-reference-family block, or say why it cannot be.

    FIVE NOT-MEASURED conditions, each distinct from a zero and from each other.
    The first is the one this block was written for:

      absent          the report PREDATES the instrument. It is NAMED and
                      contributes nothing -- never rendered or summed as zeros.
      malformed       the key is there and is not an object.
      audit_failed    v1_to_v2's try/catch caught it; the report carries the
                      message and no counters at all.
      inspected 0     it was handed nothing.
      no schema cache no class chain could be resolved, so NO FAMILY COULD BE
                      DISCOVERED. This is "did not look", not "found nothing",
                      and the instrument says so in its own reason string.

    A SIXTH condition is NOT a not-measured and is handled by the renderer:
    `docs_declaring_family == 0` means nothing in the batch could have carried a
    time reference. That is measured and vacuous -- the block ran, looked, and
    the question does not arise here.
    """
    trf = r.get("time_reference_families")
    if trf is None:
        return {"measured": False,
                "why": "this report carries no time_reference_families block "
                       "-- it PREDATES the instrument, which landed 2026-08-11"}
    if not isinstance(trf, dict):
        return {"measured": False,
                "why": "the time_reference_families block is malformed (%s)"
                       % type(trf).__name__}
    if "audit_failed" in trf:
        return {"measured": False,
                "why": "the time-reference-family audit FAILED (%s)"
                       % trf["audit_failed"]}
    inspected = trf.get("docs_inspected")
    if not isinstance(inspected, int) or inspected <= 0:
        return {"measured": False, "block": trf,
                "why": "it inspected %s document(s)" % inspected}
    if trf.get("schema_cache_available") is False:
        return {"measured": False, "block": trf,
                "why": "no schema cache was available, so no class chain could "
                       "be resolved and no family could be discovered"}
    unreadable = trf.get("docs_unreadable")
    if isinstance(unreadable, int) and unreadable >= inspected:
        return {"measured": False, "block": trf,
                "why": "all %s document(s) handed to it were unreadable"
                       % inspected}
    return {"measured": True, "block": trf, "inspected": inspected}


def trf_shape_regime(block):
    """Which of the FOUR shape-census readings a block is in, FROM THE COUNTERS.

    Derived from the numbers rather than by matching the `_reason` string, so a
    flag that disagrees with its own counters is visible instead of authoritative
    -- the renderer prints the disagreement. The four:

      not_reached          the reference census was itself vacuous. The shape
                           table could not even be attempted.
      unoccupied           statements carry a reference and EVERY ONE carries
                           exactly one. A RESULT: the undefined regime is empty
                           in this batch.
      occupied_unmeasured  multi-reference statements EXIST and not one could be
                           shaped, because every one had a referent outside the
                           batch. THE ONE ZERO THAT MUST NEVER READ AS CLEAN --
                           the regime is occupied and we did not measure it.
      measured             at least one multi-reference statement was shaped.

    `unoccupied` and `occupied_unmeasured` BOTH set `shape_census_vacuous`, and
    they are opposite findings. Separating them is the reason this function
    exists rather than the renderer reading one boolean.
    """
    if not isinstance(block, dict):
        return "not_reached"
    if block.get("reference_census_vacuous") is True:
        return "not_reached"
    if _int_or_none(block.get("docs_declaring_family")) == 0:
        return "not_reached"
    multi = _int_or_none(block.get("statements_multi_reference"))
    if multi == 0:
        return "unoccupied"
    sd = block.get("shape_denominator") or {}
    shaped = _int_or_none(sd.get("multi_slots_shaped")) if isinstance(sd, dict) else None
    if multi is None or shaped is None:
        return "not_reached"
    if shaped == 0:
        return "occupied_unmeasured"
    return "measured"


def _trf_invariants(block):
    """The equalities the instrument's own control flow guarantees.

    Every one of these is a partition or a one-increment-per-iteration identity
    read off timeReferenceFamilies.m, not a hope about the data:

      pass 2 runs once per pending record, and a pending record is appended
      exactly when `statements_multi_reference` is bumped; inside it,
      `multi_slots_examined`, one `shape` row and one `emitter` row each go up
      by one, and the slot lands in exactly one of shaped/unresolved.

    So a disagreement here is a defect in the instrument or in the JSON round
    trip, never a property of the corpus. Returns a list of
    (label, left_name, left, right_name, right).
    """
    if not isinstance(block, dict):
        return []
    sd = block.get("shape_denominator") or {}
    ed = block.get("emitter_denominator") or {}
    if not isinstance(sd, dict):
        sd = {}
    if not isinstance(ed, dict):
        ed = {}
    g = lambda d, k: _int_or_none(d.get(k))
    shape_rows = aslist(block.get("shape"))
    emit_rows = aslist(block.get("emitter"))
    dist_rows = aslist(block.get("count_distribution"))
    total = lambda rows: sum(_int_or_none(x.get("statements")) or 0
                             for x in rows if isinstance(x, dict))
    pseudo = sum(_int_or_none(x.get("statements")) or 0 for x in shape_rows
                 if isinstance(x, dict)
                 and x.get("shape_key") == TRF_NOT_SHAPEABLE)
    checks = [
        ("every multi-reference slot reaches the shape pass",
         "statements_multi_reference", g(block, "statements_multi_reference"),
         "shape_denominator.multi_slots_examined", g(sd, "multi_slots_examined")),
        ("the shape pass partitions its slots",
         "multi_slots_examined", g(sd, "multi_slots_examined"),
         "shaped + NOT SHAPEABLE",
         _int_sum(g(sd, "multi_slots_shaped"), g(sd, "multi_slots_unresolved"))),
        ("the shape pass partitions its members",
         "multi_members_examined", g(sd, "multi_members_examined"),
         "resolved + unresolved",
         _int_sum(g(sd, "multi_members_resolved"),
                  g(sd, "multi_members_unresolved"))),
        ("the shape table partitions the multi-reference slots",
         "multi_slots_examined", g(sd, "multi_slots_examined"),
         "sum of shape row statements", total(shape_rows)),
        ("the emitter table partitions the same slots",
         "multi_slots_examined", g(sd, "multi_slots_examined"),
         "sum of emitter row statements", total(emit_rows)),
        ("every multi-reference slot is attributed or visibly unattributed",
         "multi_slots_examined", g(sd, "multi_slots_examined"),
         "with + without a statement name",
         _int_sum(g(ed, "multi_slots_with_statement_name"),
                  g(ed, "multi_slots_without_statement_name"))),
        ("the count distribution covers every referencing slot",
         "statements_with_reference", g(block, "statements_with_reference"),
         "sum of distribution row statements", total(dist_rows)),
        ("the NOT-SHAPEABLE pseudo-row matches its counter",
         "multi_slots_unresolved", g(sd, "multi_slots_unresolved"),
         "statements on the `%s` row" % TRF_NOT_SHAPEABLE, pseudo),
    ]
    return [c for c in checks if c[2] is not None and c[4] is not None]


def _int_sum(*vals):
    """Sum that stays None if any addend is missing -- an absent counter must
    not turn into a 0 that makes a partition check pass."""
    if any(v is None for v in vals):
        return None
    return sum(vals)


def _trf_kind_part(shape_key):
    """The `kind=` segment of a shape key, or '' when there is none.

    The pseudo-row has no segments at all, which is why this returns '' rather
    than raising: `other` must not be searched for in a string that is not a
    shape.
    """
    if not isinstance(shape_key, str) or "|" not in shape_key:
        return ""
    first = shape_key.split("|", 1)[0].strip()
    return first if first.startswith("kind=") else ""


def _trf_shape_description(shape_key):
    """The instrument's OWN words for a shape, when it has words for it.

    trfShapeKey's header names exactly two compositions and says they are not
    the same modelling situation. Those two get its sentence, quoted; every
    other key gets nothing rather than a description invented here. NOTHING IN
    THIS FUNCTION IS A ROLE NAME -- naming `time_reference_1` is the team's
    call and is the whole subject of #52.
    """
    if not isinstance(shape_key, str) or "|" not in shape_key:
        return ""
    same_anchor = "relative_to=same" in shape_key
    diff_anchor = "relative_to=distinct" in shape_key
    # The discriminator label follows the SCHEMA's `referent_unique_by` path
    # (`value.clock` on all three families today), so the segment is matched by
    # its verdict rather than by assuming the word `clock`.
    parts = [s.strip() for s in shape_key.split("|")]
    disc = ""
    for s in parts[1:]:
        if s.startswith("relative_to=") or s.startswith("extent="):
            continue
        disc = s
        break
    if diff_anchor and disc.endswith("=same"):
        return ("the instrument's header calls this the SPLIT-ANCHOR shape: "
                "members agreeing on %s and anchored to DIFFERENT documents"
                % disc.split("=", 1)[0])
    if same_anchor and disc.endswith("=distinct"):
        return ("the instrument's header calls this the SAME-EXTENT-N-%sS "
                "shape: members on DIFFERENT %s anchored to the SAME document"
                % (disc.split("=", 1)[0].upper(), disc.split("=", 1)[0]))
    return ""


def render_time_reference_families(r, out):
    """Render one corpus's #52 block. Headline, then BOTH verdicts, then counts.

    THAT ORDER IS THE INSTRUCTION THE INSTRUMENT'S AUTHOR HANDED OVER, and it is
    not stylistic. Every count in this block has a reading that depends on which
    vacuity regime produced it, and the most dangerous of them -- multi-reference
    statements found and none of them shapeable -- prints as a table of zeros if
    a reader reaches the numbers first.
    """
    p = lambda s="": out.append(s)

    p("  #52 EVIDENCE -- TIME-REFERENCE FAMILIES PER STATEMENT (report-only,")
    p("  a SEPARATE bucket from the family-UNIQUENESS violations above: that")
    p("  one asks whether two members break the signed rule, this one asks how")
    p("  often a statement has two at all and what they look like. Never one")
    p("  number.)")
    m = time_reference_families(r)
    block = m.get("block")

    # 1. THE HEADLINE, first and unconditionally -- the instrument composes it
    #    on every path out of itself INCLUDING its early returns, so a block
    #    that measured nothing still carries one.
    if isinstance(block, dict) and block.get("headline"):
        for line in _trf_wrap(block["headline"], "      "):
            p(line)
    elif isinstance(block, dict):
        p("      *** THE BLOCK CARRIES NO `headline`. The instrument writes one")
        p("      *** on every path out of itself, so its absence means this")
        p("      *** report was not produced by it as shipped. The rows below")
        p("      *** are read straight off the counters instead.")
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed for this corpus. A corpus that could not")
        p("      be measured and a corpus that measured a ZERO are different")
        p("      facts and must not print identically.")
        # The reasons still print when the block exists: "no schema cache" is a
        # not-measured whose reason string is the explanation.
        _render_trf_verdicts(block, out)
        return

    # 2. BOTH VACUITY VERDICTS, BEFORE ANY COUNT.
    _render_trf_verdicts(block, out)

    regime = trf_shape_regime(block)
    if regime == "occupied_unmeasured":
        p("      *** THE UNDEFINED REGIME IS OCCUPIED AND WAS NOT MEASURED.")
        p("      *** %s statement(s) carry two or more references and NOT ONE"
          % block.get("statements_multi_reference", "?"))
        p("      *** could be shaped -- every one had a referent outside this")
        p("      *** batch. An empty shape table here is not 'the shapes are")
        p("      *** fine'; it is 'we did not see them'. This is the one zero")
        p("      *** in this block that must never read as clean.")
    elif regime == "unoccupied":
        p("      *** 0 multi-reference statements, over %s that carry one. That"
          % block.get("statements_with_reference", "?"))
        p("      *** is a RESULT and it agrees with the signed model, which")
        p("      *** predicts a single distribution row at 1. It is a fact")
        p("      *** about THIS SAMPLE and not about the class of documents.")

    # 3. The denominators.
    p("      DENOMINATOR ROWS (`(absent)` is a counter the report does not")
    p("      carry -- never printed as 0):")
    _ea_rows(block, TRF_DENOMINATOR, out, indent="          ")
    if _int_or_none(block.get("docs_declaring_two_families")):
        p("      *** A CLASS IN THIS BATCH DECLARES TWO TIME-REFERENCE")
        p("      *** FAMILIES. The `statements_*` counters above are")
        p("      *** (document, family) PAIRS, not documents, and nothing else")
        p("      *** in this block changes to say so.")
    if _int_or_none(block.get("docs_class_unresolved")):
        p("      *** %s document(s) name a class the schema cache could not"
          % block.get("docs_class_unresolved"))
        p("      *** resolve. Those were NOT LOOKED AT -- they are not classes")
        p("      *** that declare no family.")

    # 4. The count distribution -- the deliverable for #52.
    dist = [x for x in aslist(block.get("count_distribution"))
            if isinstance(x, dict)]
    p("      COUNT DISTRIBUTION -- populated members per slot. THE ROW AT 1 IS")
    p("      THE WELL-DEFINED CASE; every row at 2+ is a statement whose")
    p("      meaning the record calls UNDEFINED until #52 names the edges.")
    if not dist:
        p("          (no row -- no slot carries a populated member)")
    for row in sorted(dist, key=lambda x: _int_or_none(x.get("members")) or 0):
        n = _int_or_none(row.get("members"))
        p("          %10s slot(s) carry %s populated member(s)%s"
          % (row.get("statements", "?"), row.get("members", "?"),
             "   <-- UNDEFINED REGIME" if (n or 0) >= 2 else ""))

    # 5. The shapes.
    _render_trf_shapes(block, out)

    # 6. The invariants -- with their own denominator, per Rule 5 applied to
    #    this renderer's own checking.
    checks = _trf_invariants(block)
    bad = [c for c in checks if c[2] != c[4]]
    p("      INTERNAL CONSISTENCY: %d invariant(s) checked, %d disagreement(s)"
      % (len(checks), len(bad)))
    for label, ln, lv, rn, rv in bad:
        p("      *** %s: `%s` = %s but %s = %s. One of the two is wrong;"
          % (label, ln, lv, rn, rv))
        p("      *** this is a defect in the instrument or in the JSON round")
        p("      *** trip, NOT a property of the corpus.")


def _render_trf_verdicts(block, out):
    """The two vacuity verdicts and their reasons, verbatim.

    TWO FLAGS, TWO DIFFERENT QUESTIONS, and they are printed together and
    labelled because a reader who takes one for the other gets the wrong answer
    in the reassuring direction:

      reference_census_vacuous  NO DOCUMENT COULD HAVE CARRIED A REFERENCE --
                                nothing in the batch belongs to a class whose
                                chain declares a time-reference family (or we
                                could not look at all). Every count is empty by
                                construction and says nothing about time
                                references.
      shape_census_vacuous      NO STATEMENT CARRIES A SECOND REFERENCE -- and
                                it fires AGAIN, for a completely different
                                reason, when multi-reference statements were
                                found and every one had a referent outside the
                                batch. `trf_shape_regime` tells those two apart
                                from the counters; the flag alone cannot.

    Each `_reason` begins `VACUOUS:` or `MEASURED:` and is the instrument's own
    sentence. It is printed rather than paraphrased -- a paraphrase is a second
    copy to drift, and this file's own history is a list of those.
    """
    p = lambda s="": out.append(s)
    if not isinstance(block, dict):
        return
    for flag, reason, label in (
            ("reference_census_vacuous", "reference_census_vacuous_reason",
             "REFERENCE CENSUS"),
            ("shape_census_vacuous", "shape_census_vacuous_reason",
             "SHAPE CENSUS")):
        if flag not in block:
            p("      %s: NO VERDICT -- this report carries no `%s`. Absent is"
              % (label, flag))
            p("          not `false`; do not read the counts as measured.")
            continue
        verdict = "VACUOUS" if block.get(flag) else "MEASURED"
        p("      %s: %s" % (label, verdict))
        text = block.get(reason)
        if not text:
            p("          *** and it carries NO `%s`. The instrument writes one"
              % reason)
            p("          *** on every path; its absence is itself a finding.")
            continue
        for line in _trf_wrap(text, "          "):
            p(line)
        # The flag and its own sentence must agree on which way round they are.
        starts = str(text).strip().upper().startswith(verdict)
        if not starts:
            p("          *** THE FLAG AND ITS REASON DISAGREE: `%s` is %s and"
              % (flag, block.get(flag)))
            p("          *** the reason opens with the other word. Trust")
            p("          *** neither until the instrument is re-read.")
    # The flag says vacuous-or-not; only the counters say WHICH vacuum.
    regime = trf_shape_regime(block)
    p("      SHAPE-CENSUS REGIME, derived from the counters and not from the")
    p("      flag: %s" % {
        "not_reached": "NOT REACHED -- the reference census was itself vacuous",
        "unoccupied": "UNOCCUPIED -- statements carry a reference, none carries "
                      "two (a RESULT)",
        "occupied_unmeasured": "OCCUPIED AND UNMEASURED -- multi-reference "
                               "statements exist and NONE was shapeable",
        "measured": "MEASURED -- at least one multi-reference statement was "
                    "shaped",
    }[regime])


def _render_trf_shapes(block, out):
    """The shape table for one corpus, denominator first."""
    p = lambda s="": out.append(s)
    sd = block.get("shape_denominator")
    if not isinstance(sd, dict):
        sd = {}
    p("      SHAPE DENOMINATOR:")
    _ea_rows(sd, TRF_SHAPE_DENOMINATOR, out, indent="          ")
    rows = [x for x in aslist(block.get("shape")) if isinstance(x, dict)]
    real = [x for x in rows if x.get("shape_key") != TRF_NOT_SHAPEABLE]
    pseudo = [x for x in rows if x.get("shape_key") == TRF_NOT_SHAPEABLE]
    p("      SHAPES: %d table row(s) -- %d shape(s) and %d NOT-SHAPEABLE"
      % (len(rows), len(real), len(pseudo)))
    p("      pseudo-row(s). THE PSEUDO-ROW IS NOT A SHAPE. The instrument's own")
    p("      `MEASURED:` sentence above counts it among its 'distinct")
    p("      shape(s)', because that number is numel(shape) over the whole")
    p("      table -- so where a pseudo-row exists that sentence is one high.")
    p("      A SHAPE KEY DESCRIBES THE DATA AND IS NOT A ROLE NAME.")
    if not rows:
        p("          (no row -- see the shape-census verdict above for which")
        p("           of the three empty readings this is)")
        return
    for row in sorted(rows, key=lambda x: -(_int_or_none(x.get("statements")) or 0)):
        p("          %8s slot(s)  %s member(s)  %s"
          % (row.get("statements", "?"), row.get("members", "?"),
             row.get("shape_key", "?")))
        p("                    e.g. %s  [%s]  family %s"
          % (row.get("example_document_id") or "(no id)",
             row.get("example_class_name") or "(no class)",
             row.get("family") or "(unnamed)"))
        desc = _trf_shape_description(row.get("shape_key"))
        if desc:
            for line in _trf_wrap(desc, "                    "):
                p(line)
        if "other" in _trf_kind_part(row.get("shape_key")):
            p("          *** A MEMBER OF THIS FAMILY IS NOT A TIME REFERENCE.")
            p("          *** `must_refer_to_document_class` is existence-only,")
            p("          *** so it validates clean. The instrument calls this")
            p("          *** 'a finding, not something to round off'.")
    emit = [x for x in aslist(block.get("emitter")) if isinstance(x, dict)]
    ed = block.get("emitter_denominator")
    if not isinstance(ed, dict):
        ed = {}
    p("      EMITTERS (a HINT off `base.name`, which is a convention and not an")
    p("      interface): %d row(s); %s slot(s) carry a statement name, %s do not"
      % (len(emit), ed.get("multi_slots_with_statement_name", "(absent)"),
         ed.get("multi_slots_without_statement_name", "(absent)")))
    for row in sorted(emit, key=lambda x: -(_int_or_none(x.get("statements")) or 0)):
        p("          %8s  %s / name=%s / anchors=%s"
          % (row.get("statements", "?"),
             row.get("statement_class") or "(no class)",
             row.get("statement_name") or "(unnamed)",
             row.get("anchor_names") or "(none)"))


def rollup_time_reference_families(reports, out):
    """Cross-corpus #52 rollup. Shapes UNITED BY `shape_key`, never summed.

    THE UNION IS THE WHOLE POINT AND THE SUM IS A TRAP THIS REPOSITORY HAS
    ALREADY FALLEN INTO. One file over, the relaxed-edge rollup added six
    per-corpus DISTINCT counts together, so a (class, edge) pair present in
    three corpora contributed 3 -- and the published "7 of 26 divergences seen"
    was an upper bound whose true value could have been as low as 2. A shape is
    the same kind of thing: `kind=2rel | clock=distinct | relative_to=same |
    extent=2instant` is ONE shape however many corpora hold it, and the number
    that will get quoted is "how many distinct shapes does the team have to
    name". So the distinct figure here is len(union), and the summed row count
    is printed BESIDE it, named as the upper bound it is.

    Statement counts inside a row ARE summed -- those are slot counts and they
    add. The rule is about identities, not about occurrences.

    A report predating the instrument is NAMED and contributes NOTHING. It is
    never counted as a corpus that measured a zero: a union that absorbs absent
    reports shrinks toward a reassuring "nothing left to name" with every older
    report added.
    """
    p = lambda s="": out.append(s)

    measured, unmeasured = [], []
    totals = {}
    dist = {}
    shapes = {}
    emitters = {}
    regimes = {"not_reached": [], "unoccupied": [], "occupied_unmeasured": [],
               "measured": []}
    per_corpus_shape_rows = 0
    two_families, unresolved_classes = [], []
    inconsistent = []

    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        m = time_reference_families(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        b = m["block"]
        regimes[trf_shape_regime(b)].append(name)
        sd = b.get("shape_denominator") if isinstance(b.get("shape_denominator"), dict) else {}
        for key, _label in TRF_DENOMINATOR + [("docs_inspected", "")]:
            if key in b:
                v = _int_or_none(b[key])
                if v is not None:
                    totals[key] = totals.get(key, 0) + v
        for key, _label in TRF_SHAPE_DENOMINATOR:
            if key in sd:
                v = _int_or_none(sd[key])
                if v is not None:
                    totals[key] = totals.get(key, 0) + v
        if _int_or_none(b.get("docs_declaring_two_families")):
            two_families.append(name)
        if _int_or_none(b.get("docs_class_unresolved")):
            unresolved_classes.append("%s (%s)"
                                      % (name, b.get("docs_class_unresolved")))
        if [c for c in _trf_invariants(b) if c[2] != c[4]]:
            inconsistent.append(name)
        for row in aslist(b.get("count_distribution")):
            if not isinstance(row, dict):
                continue
            k = _int_or_none(row.get("members"))
            if k is None:
                continue
            dist[k] = dist.get(k, 0) + (_int_or_none(row.get("statements")) or 0)
        rows = [x for x in aslist(b.get("shape")) if isinstance(x, dict)]
        # Counted WITHOUT the pseudo-row, so this figure and the union size
        # below are the same kind of thing. Comparing a with-pseudo sum against
        # a without-pseudo union would make them differ by one for a reason
        # that has nothing to do with the overlap the comparison is about.
        per_corpus_shape_rows += len([x for x in rows
                                      if x.get("shape_key") != TRF_NOT_SHAPEABLE])
        for row in rows:
            key = row.get("shape_key", "?")
            # UNITED BY `shape_key`. The MATLAB table keys its rows on
            # (shape_key, member count), so one key can arrive as two rows from
            # a single corpus; they collapse here and the member counts are
            # kept as a SET so nothing is lost by uniting.
            ent = shapes.setdefault(key, {"statements": 0, "corpora": set(),
                                          "members": set(), "families": set(),
                                          "example": None})
            ent["statements"] += _int_or_none(row.get("statements")) or 0
            ent["corpora"].add(name)
            mem = _int_or_none(row.get("members"))
            if mem is not None:
                ent["members"].add(mem)
            if row.get("family"):
                ent["families"].add(str(row["family"]))
            if ent["example"] is None and row.get("example_document_id"):
                ent["example"] = (row["example_document_id"],
                                  row.get("example_class_name") or "(no class)",
                                  name)
        for row in aslist(b.get("emitter")):
            if not isinstance(row, dict):
                continue
            k = (row.get("shape_key", "?"),
                 row.get("statement_class") or "(no class)",
                 row.get("statement_name") or "(unnamed)",
                 row.get("anchor_names") or "(none)")
            ent = emitters.setdefault(k, {"statements": 0, "corpora": set()})
            ent["statements"] += _int_or_none(row.get("statements")) or 0
            ent["corpora"].add(name)

    p("")
    p("  #52 -- TIME REFERENCES PER STATEMENT, AND THE SHAPES WHEN THERE ARE")
    p("  TWO. REPORT ONLY, a SEPARATE bucket: do NOT add this to the")
    p("  EDGE-FAMILY UNIQUENESS table above. That one is 'two members break the")
    p("  signed uniqueness rule'; this one is 'a statement has two members at")
    p("  all', which no rule forbids and which the record calls UNDEFINED IN")
    p("  MEANING until the edges are role-named.")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable block, "
      "%d did not; %d document(s) inspected in total"
      % (len(reports), len(measured), len(unmeasured),
         totals.get("docs_inspected", 0)))
    if unmeasured:
        p("      *** NOT MEASURED in: %s" % ", ".join(unmeasured))
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure. A report that")
        p("      *** predates the instrument contributes NOTHING; it is not a")
        p("      *** corpus that measured a zero.")
    if not measured:
        p("      (nothing to total -- no corpus contributed a readable block)")
        return
    p("      SHAPE-CENSUS REGIME PER CORPUS, derived from the counters:")
    for key, label in (
            ("measured", "MEASURED -- multi-reference statements were shaped"),
            ("occupied_unmeasured",
             "OCCUPIED AND UNMEASURED -- multi-reference statements exist and "
             "NONE was shapeable  <-- never read this as clean"),
            ("unoccupied",
             "UNOCCUPIED -- statements carry a reference, none carries two "
             "(a RESULT)"),
            ("not_reached",
             "NOT REACHED -- no document could have carried a reference at "
             "all (vacuous)")):
        p("          %-22s %s" % (", ".join(regimes[key]) or "(none)", label))
    if regimes["occupied_unmeasured"]:
        p("      *** %s IS IN THE OCCUPIED-AND-UNMEASURED REGIME. The empty"
          % ", ".join(regimes["occupied_unmeasured"]))
        p("      *** shape table there means the referents were outside the")
        p("      *** batch, NOT that the shapes are fine.")
    if two_families:
        p("      *** TWO FAMILIES ON ONE CLASS in: %s. The slot counters are"
          % ", ".join(two_families))
        p("      *** (document, family) pairs there, not documents.")
    if unresolved_classes:
        p("      *** CLASSES THE CACHE COULD NOT RESOLVE in: %s. Those"
          % ", ".join(unresolved_classes))
        p("      *** documents were NOT LOOKED AT.")
    if inconsistent:
        p("      *** INTERNAL CONSISTENCY FAILED in: %s. See the per-corpus"
          % ", ".join(inconsistent))
        p("      *** block for which equality broke.")
    p("      DENOMINATOR ROWS, SUMMED over the %d readable block(s). These are"
      % len(measured))
    p("      OCCURRENCE counts and they add; the identities below do NOT.")
    _ea_rows(totals, TRF_DENOMINATOR, out, indent="        ")
    _ea_rows(totals, TRF_SHAPE_DENOMINATOR, out, indent="        ")

    p("")
    p("      COUNT DISTRIBUTION, summed across corpora (slot counts ADD; it is")
    p("      IDENTITIES that must not be summed):")
    if not dist:
        p("          (no row)")
    for k in sorted(dist):
        p("          %10d slot(s) carry %d populated member(s)%s"
          % (dist[k], k, "   <-- UNDEFINED REGIME" if k >= 2 else ""))
    over_one = sum(v for k, v in dist.items() if k >= 2)
    p("          %d slot(s) in total are in the regime #52 exists to decide."
      % over_one)

    real = dict((k, v) for k, v in shapes.items() if k != TRF_NOT_SHAPEABLE)
    pseudo = shapes.get(TRF_NOT_SHAPEABLE)
    p("")
    p("      SHAPES, UNITED BY `shape_key` ACROSS CORPORA -- NOT SUMMED.")
    p("          DENOMINATOR: %d distinct shape(s) in the union, over %d "
      "corpus report(s) that carried a readable block."
      % (len(real), len(measured)))
    if pseudo:
        p("          Plus 1 NOT-SHAPEABLE pseudo-row (%d slot(s)), which is NOT"
          % pseudo["statements"])
        p("          a shape -- it exists so the table partitions the")
        p("          multi-reference slots instead of losing them to silence.")
    if per_corpus_shape_rows != len(real):
        p("          *** the per-corpus shape-row counts ADD to %d; the union"
          % per_corpus_shape_rows)
        p("          *** is %d. %d is the distinct figure. Adding per-corpus"
          % (len(real), len(real)))
        p("          *** counts is the error that made a published '7 of 26")
        p("          *** seen' an upper bound one file over -- a shape present")
        p("          *** in three corpora would count 3.")
    if not real and not pseudo:
        p("          (empty union -- read the regime table above for which of")
        p("           the empty readings this is; it is not one fact)")
    for key, ent in sorted(real.items(),
                           key=lambda kv: (-kv[1]["statements"], kv[0])):
        p("          %8d slot(s)  members=%s  %s"
          % (ent["statements"],
             ",".join(str(x) for x in sorted(ent["members"])) or "?", key))
        p("                    seen in: %s   famil(ies): %s"
          % (", ".join(sorted(ent["corpora"])),
             ", ".join(sorted(ent["families"])) or "(unnamed)"))
        if ent["example"]:
            p("                    e.g. %s [%s] in %s"
              % (ent["example"][0], ent["example"][1], ent["example"][2]))
        desc = _trf_shape_description(key)
        if desc:
            for line in _trf_wrap(desc, "                    "):
                p(line)
        if "other" in _trf_kind_part(key):
            p("          *** A MEMBER HERE IS NOT A TIME REFERENCE AT ALL.")
            p("          *** `must_refer` is existence-only so it validates")
            p("          *** clean; the instrument calls it a finding.")

    p("")
    p("      EMITTERS, united the same way -- %d distinct (shape, class, name,"
      % len(emitters))
    p("      anchors) row(s). `base.name` is a CONVENTION, not an interface.")
    for k, ent in sorted(emitters.items(),
                         key=lambda kv: (-kv[1]["statements"], kv[0])):
        p("          %8d  %s / name=%s / anchors=%s"
          % (ent["statements"], k[1], k[2], k[3]))
        p("                    shape: %s" % k[0])
        p("                    seen in: %s" % ", ".join(sorted(ent["corpora"])))
    if not emitters:
        p("          (none)")

    _trf_reading_instructions(out)


def _trf_reading_instructions(out):
    """WHAT TO BE ALARMED BY -- every item read off timeReferenceFamilies.m.

    Nothing here is invented and nothing here names a role. #52 is the question
    of whether `time_reference_1` should become a role name; a digest that
    proposed one would be answering the team's question in its own output.
    """
    p = lambda s="": out.append(s)
    p("")
    p("      WHAT TO BE ALARMED BY IN THIS BLOCK (each item is read off")
    p("      src/did/+did2/+validate/timeReferenceFamilies.m, not invented):")
    p("        * ANY DISTRIBUTION ROW AT 2 OR MORE. The instrument's header")
    p("          states the signed model's PREDICTION as a prediction: every")
    p("          statement carries exactly one reference, the distribution has")
    p("          a single row at 1, and the shape table is vacuous. It counted")
    p("          44 code lines writing a literal `time_reference_1` and ZERO")
    p("          writing `time_reference_2` or higher, across 258 .m files, and")
    p("          found ONE site numbering a family programmatically --")
    p("          did2.convert.resolveValidIntervals's split-anchor branch,")
    p("          which the model predicts never fires. A row at 2+ is that")
    p("          prediction failing, and it is exactly the evidence #52 wants.")
    p("        * MULTI-REFERENCE STATEMENTS WITH NONE SHAPEABLE. The shape")
    p("          census reports VACUOUS for two opposite reasons. 'No statement")
    p("          carries a second one' is a result; 'every one had a referent")
    p("          outside the batch' is an occupied regime nobody measured.")
    p("          The regime table above tells them apart from the counters.")
    p("        * `other` IN A SHAPE KEY'S `kind=` PART. A member is pointing at")
    p("          something that is not a time reference. must_refer is")
    p("          existence-only, so the document validates clean.")
    p("        * `docs_declaring_two_families` ABOVE ZERO. No class declares")
    p("          two today, which is the only reason the `statements_*`")
    p("          counters can be read as documents. Above zero they are")
    p("          (document, family) pairs and nothing renames them.")
    p("        * `docs_class_unresolved` OR `docs_unclassifiable` ABOVE ZERO.")
    p("          Both are 'not looked at', not 'declares nothing'.")
    p("        * A NON-ZERO `slots_with_blank_members_only` OR `members_blank`.")
    p("          A member that is present and blank satisfies min_count and")
    p("          names no document. It belongs to the empty-required-edge")
    p("          census, and it is NOT a reference -- do not read it as one.")
    p("      WHAT THIS BLOCK CANNOT TELL YOU, stated rather than guessed:")
    p("        * WHETHER AN INDEX MEANS A ROLE. That is #52 itself and it is a")
    p("          V_eta disposition. The instrument proposes no role names and")
    p("          neither does this digest; a shape key describes what the")
    p("          referenced documents DIFFER ON, never what a member means.")
    p("        * WHETHER AN `example_document_id` IS STABLE. It is the FIRST")
    p("          statement seen in batch order, and the instrument takes")
    p("          whatever order its caller hands it -- nothing in its source")
    p("          fixes that order across runs. Treat it as a handle to open")
    p("          one instance, not as an identity.")
    p("        * HOW MANY ANCHORS AN `anchors=` STRING STANDS FOR. It is")
    p("          strjoin(unique(names)), so it DEDUPS and SORTS: two anchors")
    p("          sharing a name render as one entry and the order is gone.")
    p("          The member count on the shape row is the number.")
    p("        * WHETHER TWO DOCUMENTS SHARE AN ID. `docs_with_an_id` counts")
    p("          DISTINCT ids and the index keeps the FIRST holder, so a")
    p("          referent whose id is duplicated resolves to whichever came")
    p("          first. Nothing in the report measures how often that happens.")
    p("      *** AND THE STANDING RULE: THE CORPORA ARE A SAMPLE OF DATASETS,")
    p("      *** NOT THE UNIVERSE. A shape absent from every corpus here is")
    p("      *** UNMEASURED, not impossible.")


def epoch_association(r):
    """Read one report's epoch-association block, or say why it cannot be read.

    Four NOT-MEASURED conditions, kept apart from each other and from a zero:

      absent        the report has no `epoch_association` -- it predates the
                    counter. NOT rendered as zeros.
      malformed     the key is there and is not an object.
      inspected 0   silentLoss looked at nothing. Every count below it is
                    vacuous -- this is the original defect, and the rule is
                    unchanged: check total_docs before believing any figure.
      all unreadable  it was handed documents and could parse none.
    """
    sl = r.get("silent_loss") or {}
    if not isinstance(sl, dict):
        # `"audit_failed" in sl` on a string is a SUBSTRING test, which would
        # answer a question nobody asked. Malformed input gets its own reading.
        return {"measured": False,
                "why": "the silent_loss field is malformed (%s)"
                       % type(sl).__name__}
    if "audit_failed" in sl:
        return {"measured": False,
                "why": "the silent-loss audit FAILED (%s)" % sl["audit_failed"]}
    ea = sl.get("epoch_association")
    if ea is None:
        return {"measured": False,
                "why": "this report carries no epoch_association block -- the "
                       "counter was not wired into the run that produced it"}
    if not isinstance(ea, dict):
        return {"measured": False,
                "why": "the epoch_association block is malformed (%s)"
                       % type(ea).__name__}
    return _ea_validate(ea)


def _ea_validate(ea):
    """The two content conditions, shared by both stages of the same walk.

    Split out when the POST-MINT block arrived (#60, #86a) so the two readings
    cannot drift into disagreeing about what "measured" means. A second
    implementation of that judgement is exactly the hazard the post-mint block
    was itself designed around by RE-CALLING silentLoss rather than
    reimplementing the chain walk.
    """
    inspected = ea.get("docs_inspected")
    if not isinstance(inspected, int) or inspected <= 0:
        return {"measured": False, "block": ea,
                "why": "it inspected %s document(s)" % inspected}
    unreadable = ea.get("docs_unreadable")
    if isinstance(unreadable, int) and unreadable >= inspected:
        return {"measured": False, "block": ea,
                "why": "all %s document(s) handed to it were unreadable"
                       % inspected}
    return {"measured": True, "block": ea, "inspected": inspected}


def epoch_association_post_pass(r):
    """The SAME chain walk, re-read AFTER every batch post-pass (#60, #86a).

    `silent_loss.epoch_association` is computed inside pass 1, before
    did2.convert.epochMint has appended a single `epoch` document, so its
    `chain_docs_reaching_epoch` is 0 BY CONSTRUCTION and is not evidence about
    the corpus. This block is the same walk over the SHIPPED batch, and it is
    the only one of the two that can answer #60.

    THE TWO ARE NEVER SUMMED, SUBSTITUTED OR AVERAGED -- different questions
    over different batches. The renderer prints both, labelled by stage.

    An ABSENT key is "the run predates this instrument", never a zero -- the
    rule the pass-1 accessor already applies, which is why both end in
    _ea_validate.
    """
    ea = r.get("epoch_association_post_pass")
    if ea is None:
        return {"measured": False,
                "why": "this report carries no epoch_association_post_pass "
                       "block -- the run predates the post-mint instrument, "
                       "so the chain was measured ONLY before the mint"}
    if not isinstance(ea, dict):
        return {"measured": False,
                "why": "the epoch_association_post_pass block is malformed "
                       "(%s)" % type(ea).__name__}
    if "audit_failed" in ea:
        return {"measured": False,
                "why": "the post-mint epoch-association audit FAILED (%s)"
                       % ea["audit_failed"]}
    return _ea_validate(ea)


def _ea_rows(ea, rows, out, indent="          "):
    for key, label in rows:
        if key in ea:
            out.append("%s%10s  %s" % (indent, ea[key], label))
        else:
            # A counter the report does not carry is NOT printed as 0.
            out.append("%s%10s  %s" % (indent, "(absent)", label))


def pass1_stage(r):
    """("final" | "pre_mint" | None, why): which batch the PASS-1
    `silent_loss.epoch_association` block counted.

    Derived from the report. Equal populations are NOT enough on their own:
    PRED in DID corpus run 48944702521 read 20 documents at pass 1, the mint
    read the same 20 and appended an epoch and its session link (22), and the
    stated-rig clock fold released a syncgraph and a metadata reader (20 again),
    so `docs_inspected == migrated_count` while the block plainly predates the
    mint. The mint's own population settles it: when the mint ran, appended at
    least one epoch, and read a batch of exactly the pass-1 size, the pass-1
    block counted the batch BEFORE the mint appended, whatever the final size.
    Otherwise a block whose population equals `migrated_count` is the final
    batch (the self-adjusting case: silent_loss recomputed after the passes).
    """
    ea = epoch_association(r)
    if not ea["measured"]:
        return None, "the block could not be read"
    pop = _int_or_none(ea["block"].get("docs_inspected"))
    final = _int_or_none(r.get("migrated_count"))
    if pop is None or final is None:
        return None, "the report does not carry both a block population " \
                     "and a migrated_count"
    mint, _why = _pass_report(r, "epoch_mint")
    if mint is not None:
        mint_pop = _int_or_none(mint.get("documents_inspected"))
        minted = _int_or_none(mint.get("epochs_minted"))
        if mint_pop == pop and minted is not None and minted > 0:
            return "pre_mint", ("epoch_mint read %d document(s), the pass-1 "
                                "population, and appended %d epoch(s) to it"
                                % (mint_pop, minted))
    if pop == final:
        return "final", "the population equals migrated_count"
    return "pre_mint", "the population differs from migrated_count"


def _epoch_association_population(r):
    """Which batch the epoch-association figures describe, in one line.

    Derived from the report -- the pass-1 population against the final
    `migrated_count` -- not from a belief about the wiring, so it stays true if
    the wiring changes. Three readings, and "cannot tell" is one of them.
    """
    ea = epoch_association(r)
    if not ea["measured"]:
        return "unknown -- the block could not be read"
    pop = _int_or_none(ea["block"].get("docs_inspected"))
    final = _int_or_none(r.get("migrated_count"))
    if pop is None or final is None:
        return ("cannot be determined -- the report does not carry both a "
                "block population and a migrated_count")
    stage, why = pass1_stage(r)
    if stage == "final":
        return ("the FINAL migrated batch (%d document(s), equal to "
                "migrated_count)" % pop)
    if pop == final:
        return ("the PASS-1 batch (%d document(s)), the batch did2.convert."
                "epochMint read BEFORE appending: %s. Its size equals the "
                "migrated output only because later passes removed as many "
                "documents as the mint and its followers appended. NOT "
                "comparable with the post-pass epoch figures. See EPOCH "
                "DOCUMENT POPULATIONS below." % (pop, why))
    return ("the PASS-1 batch (%d document(s)), which is %d SMALLER than the "
            "migrated output (%d). Batch post-passes -- did2.convert.epochMint "
            "among them -- run after silent_loss is computed, so these counts "
            "are NOT comparable with the post-pass epoch figures. See EPOCH "
            "DOCUMENT POPULATIONS below."
            % (pop, final - pop, final))


def _render_post_pass_epoch_population(name, pop, p, scope=""):
    """Name the batch a post-pass `epoch` figure counted over, at the figure.

    THE OTHER HALF OF THE SAME REPAIR, and it is not decoration. The
    epoch-association block now says which batch it read, but the two figures
    that CONTRADICTED it -- `epochs minted` and `epoch documents to anchor to`
    -- print here, in the post-pass block, roughly forty lines further down. A
    reader who arrives at those does not have the epoch-association block on
    screen, so labelling only one side leaves the two numbers comparable in
    exactly the direction the defect ran: 8433 here, 0 there, nothing at either
    site saying they count different batches.

    `documents_inspected` is set on entry to every pass (epochMint.m:212,
    resolveValidIntervals.m:427), so it IS the population and is read from the
    report rather than asserted. Absent, this says so and prints no number --
    a population nobody measured must not arrive as a figure.

    Called from BOTH the per-corpus block and the rollup, because the rollup is
    where run 31508009545 actually printed 8433 against the epoch-association
    0. `scope` says whether the population is one corpus's or a sum, so a
    summed population is never read as a single batch.
    """
    batch = ("a batch of UNRECORDED size" if pop is None
             else "a batch of %d document(s)%s" % (pop, scope))
    if name == "epoch_mint":
        p("          POPULATION: `epochs minted` counts documents this pass")
        p("          ADDED to %s. It is NOT the" % batch)
        p("          same quantity as the `epoch` count in EPOCH ASSOCIATION")
        p("          above, which read the PASS-1 batch -- before this pass")
        p("          ran. Cross-checked in EPOCH DOCUMENT POPULATIONS.")
    else:
        p("          POPULATION: `epoch documents to anchor to` counts `epoch`")
        p("          documents in %s -- AFTER" % batch)
        p("          did2.convert.epochMint appended. NOT comparable with the")
        p("          `epoch` count in EPOCH ASSOCIATION above. Cross-checked")
        p("          in EPOCH DOCUMENT POPULATIONS.")


def _render_probemap_measurement(rep, p):
    """The #2 "measure first" reading -- the two numbers, and what they decide.

    REPORT-ONLY, like the pass rows above it. This block does not add a counter;
    it renders the per-count histogram (a struct array the row loop cannot print)
    and states the ONE conclusion the scalar rows already carry the evidence for:
    a #30 recording-observation is session-scoped, so `recording_obs_epoch_scoped`
    is 0 and a per-epoch probemap observation duplicates nothing that exists.

    Nothing here is derived; every value is read off the epoch_mint report.
    Absent fields (an older artifact) print nothing rather than a 0.
    """
    # An artifact that predates this instrument carries none of these fields;
    # print nothing rather than a block of "(no probemap parsed)" noise.
    if "probemap_documents_seen" not in rep and "recording_obs_seen" not in rep:
        return
    if rep.get("probemap_vacuous") is True and rep.get("overlap_vacuous") is True:
        return
    hist = rep.get("probemap_rows_by_count")
    p("          -- #2 MEASURE FIRST (epochprobemap decomposition), REPORT-ONLY --")
    total = _int_or_none(rep.get("probemap_probe_rows_total"))
    docs = _int_or_none(rep.get("probemap_docs_with_rows"))
    if total is not None and docs is not None:
        mean = ("%.2f" % (total / docs)) if docs else "n/a"
        p("          PROBES/EPOCH: %s probe row(s) over %s document(s) with "
          "rows (mean %s)" % (total, docs, mean))
    # The per-count histogram. A struct array decodes to a list of dicts (one
    # row) or a single dict (one bin); normalise before iterating.
    if isinstance(hist, dict):
        hist = [hist]
    if isinstance(hist, list) and hist:
        p("          probe-row histogram (probe_rows -> documents):")
        for row in hist:
            if not isinstance(row, dict):
                continue
            p("          %14s probe(s):  %s document(s)"
              % (row.get("probe_rows", "?"), row.get("documents", "?")))
    elif not rep.get("probemap_vacuous"):
        p("          probe-row histogram: (no char-shaped probemap parsed)")
    # The overlap conclusion, stated from the measured epoch-scoped count.
    ep = _int_or_none(rep.get("recording_obs_epoch_scoped"))
    seen = _int_or_none(rep.get("recording_obs_seen"))
    if ep is not None and seen is not None:
        if seen == 0:
            p("          #30 OVERLAP: no #30 recording-observation in this batch "
              "-- overlap not computable here")
        elif ep == 0:
            p("          #30 OVERLAP: %d #30 observation(s), 0 EPOCH-scoped -- "
              "a per-epoch probemap observation would NOT duplicate one "
              "(#30 is session-scoped; per-epoch is the deferred second pass)"
              % seen)
        else:
            p("          #30 OVERLAP: %d #30 observation(s), %d EPOCH-scoped -- "
              "a per-epoch probemap observation COULD duplicate these; inspect"
              % (seen, ep))
    unmatched = _int_or_none(rep.get("probemap_subject_strings_unmatched"))
    if unmatched:
        p("          NOTE: %d probemap subjectstring(s) matched no subject "
          "document -- the (session,subject) overlap is UNCOMPUTABLE for those"
          % unmatched)


def render_epoch_association(r, out):
    """Render one corpus's epoch-association block. Denominator first."""
    p = lambda s="": out.append(s)

    p("  EPOCH ASSOCIATION (#72): does a statement actually reach an epoch?")
    p("      MEASUREMENT ONLY -- nothing here is enforced and nothing "
      "quarantines on it.")
    m = epoch_association(r)
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed for this corpus. A corpus that could not")
        p("      be measured and a corpus that measured a ZERO are different")
        p("      facts and must not print identically.")
        return
    ea = m["block"]

    p("      DENOMINATOR: %s document(s) inspected, %s unreadable, %s classified"
      % (ea.get("docs_inspected", "?"), ea.get("docs_unreadable", "?"),
         ea.get("docs_classified", "?")))
    # THE POPULATION, printed with the denominator and never apart from it.
    # Rule 5 asks a counter how MANY things it inspected; this says WHICH, and
    # the difference is the whole defect: 633,432 documents is a true and
    # complete denominator for a batch that structurally cannot hold a minted
    # `epoch`. See epoch_populations() for the ladder that measures it.
    p("      POPULATION: %s" % _epoch_association_population(r))
    # THE NAMES IT FOLLOWED. Everything else in the block is schema-driven;
    # these are not, so a rename would send every count to zero and the report
    # would read clean -- the demo_ndi failure, where a grep against a string
    # the repository has never contained was reported as "this does not exist".
    p("      FOLLOWED: <family> -> `%s` -> `%s`, max depth %s"
      % (ea.get("anchor_edge", "?"), ea.get("terminal_class", "?"),
         ea.get("max_depth", "?")))
    for key, label in (("terminal_class_in_schema", "terminal_class"),
                       ("reference_root_in_schema", "reference_root")):
        val = ea.get(key)
        if val == 1:
            continue
        p("      *** `%s` (%s) DOES NOT LOAD FROM THE SCHEMA (%s=%s)."
          % (ea.get(label, "?"), label, key, val))
        p("      *** Every count below that mentions it is a property of the")
        p("      *** query, not of the data. Do NOT read them as zeros.")

    p("      (1) THE TIME-REFERENCE FAMILY -- does it reach anything at all?")
    _ea_rows(ea, EPOCH_ASSOCIATION_FAMILY, out)
    if ea.get("family_docs_declaring") == 0:
        p("          *** NO DOCUMENT'S CLASS DECLARES A TIME-REFERENCE FAMILY.")
        p("          *** The family counters could not fire; their zeros mean")
        p("          *** 'untested', not 'clean'.")
    for e in aslist(ea.get("family_all_empty_by_class"))[:10]:
        p("          %8s  %s.%s  family present, every member blank"
          % (e.get("count", "?"), e.get("class_name", "?"),
             e.get("edge_name", "?")))

    p("      (2) `epoch` DOCUMENTS AND `epoch_id` EDGES (checked BY NAME)")
    _ea_rows(ea, EPOCH_ASSOCIATION_EDGES, out)
    p("          NOTE: 'not in this batch' is NOT 'dangling'. A batch is a")
    p("          SAMPLE -- an edge naming a document outside it may resolve in")
    p("          a full migration (jSessionAnchor's discovery-mode orphans were")
    p("          exactly that). The three states are kept distinct; the third is")
    p("          named for what was measured.")
    for e in aslist(ea.get("epoch_id_by_class"))[:10]:
        p("          %8s  %s.epoch_id  %s"
          % (e.get("count", "?"), e.get("class_name", "?"),
             e.get("state", "?")))

    p("      (3) THE CHAIN, END TO END")
    _ea_rows(ea, EPOCH_ASSOCIATION_CHAIN, out)
    if ea.get("chain_docs_examined") == 0:
        p("          *** NO DOCUMENT CARRIES A POPULATED MEMBER, so the chain")
        p("          *** was never walked. Zero reaching an epoch means")
        p("          *** 'untested', not 'nothing reaches one'.")
    for e in aslist(ea.get("chain_terminus_by_class"))[:10]:
        p("          %8s  chain terminated at: %s"
          % (e.get("count", "?"), e.get("class_name", "?")))


def rollup_epoch_association(reports, out):
    """Cross-corpus epoch association, denominator first and unmeasured named.

    The rollup is the number that gets quoted -- in a plan document, in a commit
    message, in CLAUDE.md -- so it is computed here rather than hand-summed from
    the per-corpus blocks. That is not a hypothetical: 562,422 was recorded as
    an inspected total and was the six corpora with one of them contributing its
    `migrated_count` instead. Corpora that contributed nothing readable are
    NAMED and excluded, never summed in as zeros.
    """
    p = lambda s="": out.append(s)

    measured, unmeasured = [], []
    totals = {}
    empty_rows, edge_rows, term_rows = {}, {}, {}
    schema_warn = []
    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        m = epoch_association(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        ea = m["block"]
        for key, _label in (EPOCH_ASSOCIATION_FAMILY + EPOCH_ASSOCIATION_EDGES
                            + EPOCH_ASSOCIATION_CHAIN
                            + [("docs_inspected", ""), ("docs_unreadable", ""),
                               ("docs_classified", "")]):
            if key in ea:
                try:
                    totals[key] = totals.get(key, 0) + int(ea[key] or 0)
                except (TypeError, ValueError):
                    pass
        if ea.get("terminal_class_in_schema") != 1 or \
                ea.get("reference_root_in_schema") != 1:
            schema_warn.append(name)
        for e in aslist(ea.get("family_all_empty_by_class")):
            key = "%s.%s" % (e.get("class_name", "?"), e.get("edge_name", "?"))
            empty_rows[key] = empty_rows.get(key, 0) + int(e.get("count") or 0)
        for e in aslist(ea.get("epoch_id_by_class")):
            key = "%s.epoch_id  %s" % (e.get("class_name", "?"),
                                       e.get("state", "?"))
            edge_rows[key] = edge_rows.get(key, 0) + int(e.get("count") or 0)
        for e in aslist(ea.get("chain_terminus_by_class")):
            key = str(e.get("class_name", "?"))
            term_rows[key] = term_rows.get(key, 0) + int(e.get("count") or 0)

    p("")
    p("  EPOCH ASSOCIATION (#72) -- MEASUREMENT ONLY, nothing is enforced")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable "
      "epoch-association block, %d did not; %d document(s) inspected in total"
      % (len(reports), len(measured), len(unmeasured),
         totals.get("docs_inspected", 0)))
    # THE POPULATION, beside the denominator, for the same reason as the
    # per-corpus block: the totals below are a true sum over a batch that is
    # not the migrated output, and a reader comparing them with the mint's
    # figures further down has no way to know that from the numbers alone.
    pre_mint = [str(r.get("corpus") or "report #%d" % (i + 1))
                for i, r in enumerate(reports)
                if epoch_populations(r)["ea_is_final_stage"] is False]
    if pre_mint:
        p("      POPULATION: the PASS-1 batch in %s -- smaller than the "
          "migrated output, and measured BEFORE did2.convert.epochMint runs."
          % ", ".join(pre_mint))
        p("      NOT comparable with the post-pass `epoch` figures. See EPOCH")
        p("      DOCUMENT POPULATIONS below, which reconciles them.")
    else:
        p("      POPULATION: the FINAL migrated batch in every corpus that "
          "carried a readable block.")
    if unmeasured:
        p("      *** NOT MEASURED in: %s" % ", ".join(unmeasured))
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure.")
    if not measured:
        p("      (nothing to total -- no corpus contributed a readable block)")
        return
    if schema_warn:
        p("      *** the followed class names DID NOT LOAD from the schema in:")
        p("      *** %s. Their counts are a property of the query."
          % ", ".join(schema_warn))

    p("      (1) THE TIME-REFERENCE FAMILY")
    _ea_rows(totals, EPOCH_ASSOCIATION_FAMILY, out, indent="        ")
    p("      (2) `epoch` DOCUMENTS AND `epoch_id` EDGES")
    _ea_rows(totals, EPOCH_ASSOCIATION_EDGES, out, indent="        ")
    p("      (3) THE CHAIN, END TO END")
    _ea_rows(totals, EPOCH_ASSOCIATION_CHAIN, out, indent="        ")

    for label, table in (("FAMILIES PRESENT AND ENTIRELY BLANK", empty_rows),
                         ("epoch_id EDGES BY CLASS AND STATE", edge_rows),
                         ("CHAIN TERMINI (non-epoch)", term_rows)):
        p("      %s: %d occurrence(s) across %d row(s)"
          % (label, sum(table.values()), len(table)))
        for key, n in sorted(table.items(), key=lambda kv: (-kv[1], kv[0])):
            p("        %8d  %s" % (n, key))
        if not table:
            p("        (none)")


# --- WHICH BATCH DID EACH `epoch` FIGURE COUNT OVER? ----------------------
#
# THE DEFECT THIS EXISTS TO PREVENT, stated as it happened.
#
# Corpus run 31508009545 (head 602ee141, all 7 jobs green) printed all of these
# from the same six corpora, in one digest, and reconciled none of them:
#
#     epoch_mint                 8433 epochs minted
#     valid_interval_decompose   8433 epoch documents to anchor to
#     epoch association          0 `epoch` document(s) in this batch
#                                0 REACH AN EPOCH  <-- "the number the
#                                                      decision rests on"
#
# Two counters said 8,433 epoch documents exist; a third said none did. A
# reader had no way to tell from the output whether 8,433 minted epochs were
# failing to reach the documents that should reference them (a migration
# defect) or whether one counter was looking somewhere else (a measurement
# defect). Those are opposite conclusions and both are actionable.
#
# IT IS THE SECOND, AND THE PIPELINE ORDER IS WHAT DOES IT.
# `tests/+did2/+unittest/+helpers/runCorpusDiscovery.m:61` calls
# `did2.convert.v1_to_v2`, which computes `result.silent_loss` at
# `v1_to_v2.m:382` over the pass-1 batch. Every batch post-pass runs AFTER
# that, at runCorpusDiscovery.m:70-302 -- epochMint at :136. Nothing recomputes
# `silent_loss`. So the epoch-association block reads a batch that CANNOT
# contain a minted `epoch` document, and its zero is a property of WHEN it ran.
#
# The corpus's own numbers say so without needing the source read (Soph):
#
#     silent_loss inspected           254304   pass 1
#     epoch_mint documents_inspected  254239   after two passes that also drop
#     epochs minted                    +176
#     valid_interval documents_inspected 254415  = 254239 + 176, exactly
#     migrated_count                   254415
#
# Every pass sets `documents_inspected = numel(result.migrated)` on entry
# (epochMint.m:212, resolveSessionAnchors.m:355, resolveValidIntervals.m:427),
# so that ladder is the batch growing under the passes, measured four times.
#
# WHAT THIS BLOCK DOES ABOUT IT. It prints the ladder, labels every `epoch`
# figure with the population it counted over, and splits them into two sets:
#
#   COMMENSURABLE -- all count `epoch` documents in a POST-MINT batch. They
#                    must be equal. A disagreement means epochs were minted and
#                    then lost, and it exits non-zero.
#   NOT COMMENSURABLE -- measured before the mint. Printed with the size of the
#                    gap, and the "REACH AN EPOCH" figure explicitly stripped of
#                    its authority while it is measured at that stage.
#
# THE SPLIT IS DERIVED FROM THE REPORT, NOT HARDCODED. A corpus whose
# epoch-association population already equals `migrated_count` has been measured
# on the final batch, and its figures move INTO the commensurable set and get
# cross-checked like the rest. So if the wiring is ever fixed -- silent_loss
# recomputed after the passes -- this instrument starts enforcing on its own
# instead of going quiet. That is deliberate: the rule against absence-as-
# evidence applies to the digest's own stage assumptions too.


def _pass_report(r, key):
    """One batch-pass report, or (None, why it cannot be read).

    FOUR states, and collapsing any two of them is how a zero becomes a lie:
    absent (not wired into the run), malformed, `pass_failed` (the harness guard
    caught a throw and the documents are in pass-1 form), and `ran == false`
    (a legitimate no-op). None of them is a measurement of zero.
    """
    rep = r.get(key)
    if rep is None:
        return None, "no `%s` block -- the pass was not wired into this run" % key
    if not isinstance(rep, dict):
        return None, "the `%s` block is malformed (%s)" % (key, type(rep).__name__)
    if rep.get("pass_failed"):
        return None, "`%s` FAILED (%s) -- its documents are in pass-1 form" \
                     % (key, rep["pass_failed"])
    if rep.get("ran") is False:
        return None, "`%s` did not run (non-V_eta target, or an empty batch)" % key
    return rep, None


# THE EPOCH ENTITY TYPE IS IDENTIFIED BY ITS NODE, NOT ITS STORED NAME.
# An entity type's stored `name` is its node's ontology label (did-schema
# dc116fd; Jess Haley 2026-10-22 [vocabulary nodes] L1, L2), so it changes when
# the schema changes and the node does not. The node is the one
# did2.build.vocabulary('entity_type', 'epoch') answers (src/did/+did2/+build/
# vocabulary.m) and did-schema's binding_registry_meta.json entity_type_bindings
# row for "recording epoch" holds.
EPOCH_TYPE_NODE = "EMPTY:0000383"

# FALLBACK ONLY, for a report that carries no `by_entity_type_node`: the
# keys `by_entity_type` has been written under, each matlab.lang.makeValidName
# of the stored name -- `epoch` before the label flip, `recordingEpoch`
# ("recording epoch") after it. A report that counted the type under any other
# name is not recognised here; that is why the node table is preferred.
EPOCH_TYPE_NAME_KEYS = ("epoch", "recordingEpoch")


def epoch_entity_type_count(r):
    """(count, label) of `entity` documents of the epoch type in the FINAL
    census, or (None, None) when the report carries neither table.

    Prefers `by_entity_type_node` (rows {node, name, count}; matched by NODE).
    Falls back to `by_entity_type` (keyed by name) for reports written before
    the node table existed, accepting the pre- and post-flip names."""
    rows = r.get("by_entity_type_node")
    if rows is not None:
        n = 0
        for row in aslist(rows):
            if isinstance(row, dict) and \
                    str(row.get("node") or "").strip() == EPOCH_TYPE_NODE:
                n += _int_or_none(row.get("count")) or 0
        return n, "by_entity_type_node `%s`" % EPOCH_TYPE_NODE
    by_type = r.get("by_entity_type")
    if isinstance(by_type, dict):
        present = [k for k in EPOCH_TYPE_NAME_KEYS if by_type.get(k) is not None]
        if present:
            n = sum(_int_or_none(by_type.get(k)) or 0 for k in present)
            return n, "by_entity_type %s (by NAME; no node table)" % \
                " + ".join("`%s`" % k for k in present)
    return None, None


def epoch_populations(r):
    """Every `epoch` figure in one report, tagged with the batch it counted.

    Returns a dict. `ladder` is [(population, label, note)] in pipeline order,
    with a None population where the report cannot supply one -- absent is not
    zero. `commensurable` and `pre_mint` are [(count, label)]. `unreadable` is
    the reasons, named. `disagreement` is None or the message.

    WHY `by_class` IS IN THE COMMENSURABLE SET. It is not the pass-1 census: it
    is recomputed from `result.migrated` by every post-pass that touches the
    batch (`recountSummary`, epochMint.m:702, resolveSessionAnchors.m:829,
    resolveValidIntervals.m:1123) and the last one to run is what
    writeCorpusReport.m:35 persists. So it is a FINAL class census and the
    minted epochs must appear in it. It is also the only one of the three that
    would notice a later pass DELETING an epoch document.
    """
    reading = {"ladder": [], "commensurable": [], "pre_mint": [],
               "unreadable": [], "disagreement": None, "not_comparable": None,
               "ea_is_final_stage": None, "gap": None, "post_pass": None}

    final = _int_or_none(r.get("migrated_count"))

    # (0) THE POST-MINT CHAIN (#60, #86a). Read FIRST so the pre-mint
    # annotation further down can name it -- the whole point of the block is
    # that a reader who reaches the "0 REACH AN EPOCH" caution should find the
    # real number in the same breath rather than an instruction to go looking.
    #
    # `None` means the report has no such key AT ALL (a run older than the
    # instrument), which is different from present-and-unreadable. The
    # renderer keeps the three cases apart and only the first keeps the
    # original "UNMEASURED" wording.
    post = epoch_association_post_pass(r)
    reading["post_pass"] = None if (
        not post["measured"]
        and "carries no epoch_association_post_pass" in post["why"]) else post
    if reading["post_pass"] is not None and not post["measured"]:
        reading["unreadable"].append(
            "epoch_association_post_pass: %s" % post["why"])

    # (1) the pass-1 stage -- what silent_loss actually read.
    ea = epoch_association(r)
    ea_pop = None
    if ea["measured"]:
        block = ea["block"]
        ea_pop = _int_or_none(block.get("docs_inspected"))
        ea_epochs = _int_or_none(block.get("epoch_documents"))
        ea_reach = _int_or_none(block.get("chain_docs_reaching_epoch"))
        # THE DERIVED SPLIT. Same population as the final batch => the block was
        # measured on the migrated output and its figures are comparable.
        reading["ea_is_final_stage"] = (pass1_stage(r)[0] == "final")
        bucket = ("commensurable" if reading["ea_is_final_stage"]
                  else "pre_mint")
        if ea_epochs is not None:
            reading[bucket].append(
                (ea_epochs, "epoch_association: `epoch` document(s) in "
                            "the batch it read"))
        # REACH AN EPOCH is NEVER put in the equality check -- it counts
        # STATEMENTS that reach an epoch, not epoch documents, so it is not the
        # same quantity as the three below and must not be summed with them.
        # It is carried so the annotation can name it, which is the whole
        # point: it is the figure the epoch decision was going to be taken on.
        if ea_reach is not None:
            reading["reach_epoch"] = ea_reach
        if ea_pop is not None and final is not None:
            reading["gap"] = final - ea_pop
    else:
        reading["unreadable"].append("epoch_association: %s" % ea["why"])

    reading["ladder"].append(
        (ea_pop, "silent_loss / epoch_association",
         "PASS 1 (did2.convert.v1_to_v2 computes it before any post-pass)"))

    # (2) the mint.
    mint, why = _pass_report(r, "epoch_mint")
    if why:
        reading["unreadable"].append(why)
        reading["ladder"].append((None, "epoch_mint", "batch post-pass"))
    else:
        reading["ladder"].append(
            (_int_or_none(mint.get("documents_inspected")), "epoch_mint",
             "batch post-pass -- the batch BEFORE the mint appends"))
        minted = _int_or_none(mint.get("epochs_minted"))
        existing = _int_or_none(mint.get("epochs_found_existing"))
        if minted is None:
            reading["unreadable"].append(
                "epoch_mint carries no `epochs_minted` counter")
        else:
            # `epochs_found_existing` is part of the population and not part of
            # the mint's work: an epoch already in the batch is one the next
            # pass will also see. Absent it reads as unknown, so the row says so
            # rather than quietly assuming none.
            if existing is None:
                reading["unreadable"].append(
                    "epoch_mint carries no `epochs_found_existing` counter -- "
                    "its contribution to the population is UNKNOWN, so it is "
                    "not compared")
            else:
                reading["commensurable"].append(
                    (minted + existing,
                     "epoch_mint: minted %d + already present %d"
                     % (minted, existing)))

    # (3) the last pass, which counts `epoch` documents in the batch it got.
    vid, why = _pass_report(r, "valid_interval_decompose")
    if why:
        reading["unreadable"].append(why)
        reading["ladder"].append(
            (None, "valid_interval_decompose", "batch post-pass"))
    else:
        reading["ladder"].append(
            (_int_or_none(vid.get("documents_inspected")),
             "valid_interval_decompose", "batch post-pass"))
        seen = _int_or_none(vid.get("epoch_documents_seen"))
        if seen is None:
            reading["unreadable"].append(
                "valid_interval_decompose carries no `epoch_documents_seen`")
        else:
            reading["commensurable"].append(
                (seen, "valid_interval_decompose: epoch documents to anchor to"))

    # (4) the end of the pipeline.
    reading["ladder"].append((final, "migrated_count", "END OF PIPELINE"))
    by_class = r.get("by_class")
    if not isinstance(by_class, dict):
        reading["unreadable"].append(
            "the report carries no `by_class` -- the FINAL class census is "
            "the only figure that would notice an epoch DELETED after minting")
    else:
        n_epoch = class_count(normalised_class_index(by_class), "epoch")
        label = "by_class: `epoch` in the FINAL class census"
        # did-schema #88: an epoch is an `entity` of type epoch, which by_class
        # counts under `entity`; the report carries the type separately.
        n_typed, typed_label = epoch_entity_type_count(r)
        if n_typed is not None:
            n_epoch += n_typed
            label = ("by_class `epoch` + %s in the FINAL class census"
                     % typed_label)
        reading["commensurable"].append((n_epoch, label))

    values = set(v for v, _label in reading["commensurable"])
    if len(values) > 1:
        reading["disagreement"] = (
            "%d figure(s) counting `epoch` documents in a POST-MINT batch do "
            "NOT agree: %s" % (len(reading["commensurable"]),
                               ", ".join("%d (%s)" % (v, lab) for v, lab
                                         in reading["commensurable"])))
    return reading


def _render_epoch_populations(reading, p, scope):
    """Shared renderer for one corpus and for the rollup. Returns findings."""
    findings = []
    p("  EPOCH DOCUMENT POPULATIONS -- WHICH BATCH EACH FIGURE COUNTED (%s)"
      % scope)
    # RULE 5. The denominator here is how many populations could be read at
    # all, because that is what bounds every comparison below it.
    readable = [v for v, _l, _n in reading["ladder"] if v is not None]
    p("      DENOMINATOR: %d of %d pipeline stage(s) reported a population; "
      "%d figure(s) comparable, %d measured pre-mint, %d unreadable"
      % (len(readable), len(reading["ladder"]),
         len(reading["commensurable"]), len(reading["pre_mint"]),
         len(reading["unreadable"])))
    for why in reading["unreadable"]:
        p("      *** NOT MEASURED: %s." % why)

    p("      THE LADDER -- documents in the batch when each instrument ran:")
    for value, label, note in reading["ladder"]:
        p("        %10s  %-32s %s"
          % ("(absent)" if value is None else value, label, note))

    ladder_flat = (len(set(readable)) <= 1)
    if readable and not ladder_flat:
        p("      *** THE LADDER IS NOT FLAT (%d .. %d). The instruments below"
          % (min(readable), max(readable)))
        p("      *** did NOT read the same batch. A figure from one stage is")
        p("      *** not comparable with a figure from another.")

    p("      `epoch` DOCUMENTS, POST-MINT -- COMMENSURABLE, must agree:")
    if not reading["commensurable"]:
        p("        (none readable -- nothing to cross-check, which is")
        p("         'untested', not 'agreed')")
    for value, label in reading["commensurable"]:
        p("        %10d  %s" % (value, label))
    if reading["not_comparable"]:
        # A SUM IS NOT COMPARABLE WITH A SUM OVER A DIFFERENT SET. This is the
        # 562,422 error in miniature -- six corpora with one of them
        # substituting a different counter -- and here it would fire as a
        # migration defect on two corpora that are each internally consistent.
        p("      *** THESE SUMS ARE NOT COMPARABLE: %s"
          % reading["not_comparable"])
        p("      *** No conclusion is drawn from the difference. Read the")
        p("      *** per-corpus blocks, which compare like with like.")
    elif reading["disagreement"]:
        p("      *** %s" % reading["disagreement"])
        p("      *** These count the SAME THING over the SAME batch. A")
        p("      *** difference means `epoch` documents were minted and then")
        p("      *** lost, which is a MIGRATION defect, not a reporting one.")
        findings.append(reading["disagreement"])
    elif len(reading["commensurable"]) > 1:
        p("      -> AGREE (%d figure(s), all %d)."
          % (len(reading["commensurable"]),
             reading["commensurable"][0][0]))
    elif len(reading["commensurable"]) == 1:
        p("      *** ONE figure only -- nothing to cross-check it against.")
        p("      *** An unopposed figure is untested, not confirmed.")

    # REACH AN EPOCH is never left bare. Either it is annotated as a stage
    # artefact below, or -- once the block is measured on the final batch -- it
    # is announced as a real measurement here, so the two readings of the same
    # printed number cannot be confused for one another.
    if reading.get("ea_is_final_stage") and reading.get("reach_epoch") is not None:
        p("      `REACH AN EPOCH` = %d, measured on the FINAL migrated batch"
          % reading["reach_epoch"])
        p("      (the epoch-association population equals migrated_count). At")
        p("      this stage it is a real measurement, not a stage artefact.")

    # The pre-mint section prints only when something was ACTUALLY measured
    # pre-mint. When the epoch-association block has been measured on the final
    # batch its figures moved into the commensurable set above, and printing an
    # empty "do not compare these" warning would be the reverse of this block's
    # job: a caution about a hazard that is no longer there.
    if reading["pre_mint"]:
        p("      `epoch` FIGURES MEASURED PRE-MINT -- NOT COMMENSURABLE with")
        p("      the set above. DO NOT COMPARE THEM:")
        for value, label in reading["pre_mint"]:
            p("        %10d  %s" % (value, label))
        if reading.get("reach_epoch") is not None:
            p("        %10d  epoch_association: REACH AN EPOCH"
              % reading["reach_epoch"])
        gap = reading.get("gap")
        p("      *** silent_loss is computed inside did2.convert.v1_to_v2")
        p("      *** (v1_to_v2.m:382); every batch post-pass, did2.convert.")
        p("      *** epochMint included, runs AFTER it and nothing recomputes")
        p("      *** it. So no minted `epoch` document can be in the batch it")
        p("      *** read%s."
          % ("" if gap is None
             else ", which is the SAME SIZE as the migrated output only "
                  "because later passes removed as many documents as the "
                  "mint appended (the mint read this very batch)" if gap == 0
             else ", which is %d document(s) smaller than "
                  "the migrated output" % gap))
        p("      *** A 0 here is a property of WHEN the counter ran.")
        if reading.get("reach_epoch") == 0:
            p("      *** `REACH AN EPOCH` is labelled 'the number the decision")
            p("      *** rests on'. AT THIS STAGE IT CANNOT BE ANYTHING BUT 0,")
            p("      *** so it is not evidence that nothing reaches an epoch.")
            post = reading.get("post_pass")
            if post is None:
                # Unchanged wording for a run with no post-mint block: the
                # value really is unmeasured there, and softening this line
                # for a report that predates the instrument would be the
                # reassuring direction.
                p("      *** The post-mint value is UNMEASURED. Do not take the")
                p("      *** epoch decision on it.")
            elif not post["measured"]:
                p("      *** The post-mint block IS present and is NOT")
                p("      *** readable: %s." % post["why"])
                p("      *** That is 'nobody looked', not 'nothing reaches an")
                p("      *** epoch'. Still do not take the epoch decision.")
            else:
                blk = post["block"]
                p("      *** THE POST-MINT VALUE IS MEASURED, and it is the")
                p("      *** one #60 is answerable from:")
                p("      ***     %s document(s) inspected AFTER every batch"
                  % blk.get("docs_inspected"))
                p("      ***     post-pass (the SHIPPED batch)")
                p("      ***     %s `epoch` document(s) in it"
                  % blk.get("epoch_documents", "(absent)"))
                p("      ***     %s REACH AN EPOCH"
                  % blk.get("chain_docs_reaching_epoch", "(absent)"))
                p("      *** The two numbers answer DIFFERENT questions over")
                p("      *** DIFFERENT batches. Never sum or substitute them.")
    return findings


def render_epoch_populations(r, out):
    """Per corpus. Returns findings (the disagreement, if any)."""
    p = lambda s="": out.append(s)
    return _render_epoch_populations(epoch_populations(r), p, "this corpus")


def rollup_epoch_populations(reports, out):
    """Cross-corpus, summed per stage. Returns findings.

    Summed rather than re-derived, and the corpora that could not contribute a
    given stage are NAMED -- a corpus missing from a sum must not read as a
    corpus contributing zero. That is the 562,422 error, which was six corpora
    with one of them substituting a different counter.
    """
    p = lambda s="": out.append(s)
    p("")

    combined = {"ladder": [], "commensurable": [], "pre_mint": [],
                "unreadable": [], "disagreement": None, "not_comparable": None,
                "ea_is_final_stage": None, "gap": None, "post_pass": None}
    if not reports:
        p("  EPOCH DOCUMENT POPULATIONS: no corpus report to read.")
        return []

    per = [epoch_populations(r) for r in reports]
    names = [str(r.get("corpus") or "report #%d" % (i + 1))
             for i, r in enumerate(reports)]

    # The ladder rows are positional and identical across corpora by
    # construction (epoch_populations always appends all four), so summing by
    # index is sound. A stage absent in one corpus is NAMED, not zero-filled.
    for idx in range(len(per[0]["ladder"])):
        total, missing = 0, []
        for name, reading in zip(names, per):
            value = reading["ladder"][idx][0]
            if value is None:
                missing.append(name)
            else:
                total += value
        label = per[0]["ladder"][idx][1]
        note = per[0]["ladder"][idx][2]
        if missing:
            note = "%s  [NOT from: %s]" % (note, ", ".join(missing))
        combined["ladder"].append(
            (None if len(missing) == len(names) else total, label, note))

    contributors = {}
    for bucket in ("commensurable", "pre_mint"):
        labels = []
        for reading in per:
            for _v, label in reading[bucket]:
                base = label.split(":")[0]
                if base not in labels:
                    labels.append(base)
        for base in labels:
            total, sources = 0, []
            for name, reading in zip(names, per):
                for value, label in reading[bucket]:
                    if label.split(":")[0] == base:
                        total += value
                        sources.append(name)
            if bucket == "commensurable":
                contributors[base] = tuple(sources)
            combined[bucket].append(
                (total, "%s (summed over %d of %d corpora)"
                        % (base, len(sources), len(reports))))

    reach = [reading["reach_epoch"] for reading in per
             if reading.get("reach_epoch") is not None]
    if reach:
        combined["reach_epoch"] = sum(reach)
    combined["ea_is_final_stage"] = all(
        reading.get("ea_is_final_stage") for reading in per)
    gaps = [reading["gap"] for reading in per if reading["gap"] is not None]
    if gaps:
        combined["gap"] = sum(gaps)

    # THE POST-MINT CHAIN, SUMMED -- and summed under the 562,422 rule: a
    # corpus that cannot contribute is NAMED, never zero-filled, because a sum
    # missing a corpus reads exactly like a sum including a clean one.
    #
    # ALL-OR-NOTHING, deliberately. A partial sum here would be the worst
    # available output: `287 REACH AN EPOCH` over four corpora when six ran
    # looks like a measurement of the run and is a measurement of part of it.
    # So a single unmeasured corpus demotes the whole rollup to unmeasured,
    # with the reason naming which corpora were missing.
    post_per = [(name, reading.get("post_pass"))
                for name, reading in zip(names, per)]
    if all(post is None for _n, post in post_per):
        combined["post_pass"] = None            # nothing carries the key
    elif all(post is not None and post["measured"] for _n, post in post_per):
        summed = {}
        for key in ("docs_inspected", "docs_unreadable", "docs_classified",
                    "epoch_documents", "chain_docs_with_member",
                    "chain_docs_reaching_epoch",
                    "chain_docs_terminating_elsewhere"):
            values = [post["block"].get(key) for _n, post in post_per]
            if all(isinstance(v, int) for v in values):
                summed[key] = sum(values)
        combined["post_pass"] = {"measured": True, "block": summed,
                                 "inspected": summed.get("docs_inspected")}
    else:
        absent = [n for n, post in post_per if post is None]
        bad = ["%s (%s)" % (n, post["why"])
               for n, post in post_per if post is not None
               and not post["measured"]]
        why = []
        if absent:
            why.append("no block at all in: %s" % ", ".join(absent))
        if bad:
            why.append("present but unreadable in: %s" % "; ".join(bad))
        combined["post_pass"] = {
            "measured": False,
            "why": ("%d of %d corpora could not contribute, so no total is "
                    "printed -- %s" % (len(absent) + len(bad), len(names),
                                       "; ".join(why)))}
    for name, reading in zip(names, per):
        for why in reading["unreadable"]:
            combined["unreadable"].append("%s: %s" % (name, why))

    # THE ROLLUP DOES NOT INDEPENDENTLY CLAIM A MIGRATION DEFECT, and the
    # reason is arithmetic rather than caution. If every figure is contributed
    # by the SAME corpora, per-corpus agreement forces sum agreement: each
    # corpus contributes one value x_i to every label, so every sum is the same
    # sum of the same x_i. So a sum-level disagreement can arise ONLY from
    # unequal contributing sets -- which is not a fact about epochs at all.
    #
    # It was written the other way first, and that version FIRED, red, on two
    # corpora that were each internally consistent: corpus A carried a
    # by_class and corpus B did not, so 150+150+100 "disagreed". That is the
    # 562,422 error exactly -- comparing figures whose denominators differ --
    # arriving inside the instrument built to stop it.
    #
    # What survives is the guard and the forwarding: name the mismatch in the
    # contributing sets and draw no conclusion from it, and pass every
    # per-corpus finding up, unconditionally, so a real defect in one corpus
    # cannot be absorbed into a total.
    sets = set(contributors.values())
    if len(sets) > 1:
        combined["not_comparable"] = "; ".join(
            "%s from %s" % (base, ", ".join(src) or "(no corpus)")
            for base, src in sorted(contributors.items()))
    elif len(set(v for v, _label in combined["commensurable"])) > 1:
        # Same contributing set and the sums still differ: by the argument
        # above that is impossible unless this digest's own summing is broken,
        # so it is reported as a DIGEST defect, not as a migration one.
        combined["disagreement"] = (
            "the sums differ while every figure was contributed by the SAME "
            "corpora, which is arithmetically impossible if the per-corpus "
            "figures agree. THIS IS A DEFECT IN census_digest.py, not in the "
            "migration: %s"
            % ", ".join("%d (%s)" % (v, lab)
                        for v, lab in combined["commensurable"]))

    findings = _render_epoch_populations(
        combined, p, "ACROSS ALL %d CORPORA" % len(reports))
    # Forwarded UNCONDITIONALLY. A per-corpus disagreement that cancels in the
    # sum is still a disagreement, and summing is how the 4,563-document JH row
    # nearly hid.
    for name, reading in zip(names, per):
        if reading["disagreement"]:
            p("      *** %s: %s" % (name, reading["disagreement"]))
            p("      *** A corpus disagrees with ITSELF. The sums above cannot")
            p("      *** show this; read that corpus's own block.")
            findings.append("%s: %s" % (name, reading["disagreement"]))
    return findings


def render_post_passes(r, out, chain=None):
    """Render the batch post-pass reports, denominator (the pass list) first.

    SIX distinguishable states per pass now, and keeping them distinguishable
    is the entire job:

      unmeasured    the pass RAN -- the harness composes it -- and attaches no
                    report struct at all, so nothing about it can reach this
                    artifact. Counted and NAMED. It used to be omitted, which
                    made it print identically to a pass that does not exist.
      absent        the report does not carry the field -- the pass was not
                    wired into the run that produced it (or the report predates
                    the wiring). NOT rendered as zeros.
      pass_failed   the harness guard (did2.unittest.helpers.runBatchPass)
                    caught a throw. Rendered as a *** banner: the documents are
                    in pass-1 form and the run's other numbers describe a
                    migration that did not include this pass.
      ran == false  the pass returned early -- a non-V_eta target, or an empty
                    batch. A legitimate no-op, and a different fact from both
                    of the above.
      not_in_chain  the render table names it and no report-writing call site
                    composes it. Stale in the reassuring direction.
      otherwise     the counters.

    The expected set comes from `harness_pass_chain`, not from POST_PASSES --
    see the block above that function for why the two must not be the same
    list.
    """
    p = lambda s="": out.append(s)

    chain = chain or harness_pass_chain()
    exp = post_pass_expectations(chain)
    present = [e for e in exp
               if e["field"] and isinstance(r.get(e["field"]), dict)]
    unmeasured = [e for e in exp if e["state"] == "unmeasured"]
    p("  batch post-passes: %d expected%s, %d carry a report here, "
      "%d UNMEASURED BY CONSTRUCTION"
      % (len(exp), "" if chain["derived"] else " (NOT DERIVED -- render-table "
         "floor)", len(present), len(unmeasured)))
    if unmeasured:
        p("      *** the %d unmeasured: %s"
          % (len(unmeasured),
             ", ".join("did2.convert.%s" % e["fn"] for e in unmeasured)))

    for e in exp:
        name, fn, rows = e["field"], "did2.convert.%s" % e["fn"], e["rows"]
        if e["state"] == "unmeasured":
            p("      %-22s RAN, MEASURED BY NOTHING -- %s attaches no report"
              % (e["fn"], fn))
            p("      %-22s struct to `result`, so this artifact carries no"
              % "")
            p("      %-22s counter, no denominator and no failure of its work."
              % "")
            continue
        if e["state"] == "unrendered":
            rep = r.get(name)
            p("      %-22s result.%s IS CARRIED and this digest has NO ROWS"
              % (e["fn"], name))
            p("      %-22s for it (%d key(s) unread in the artifact)"
              % ("", len(rep) if isinstance(rep, dict) else 0))
            continue
        if e["state"] == "not_in_chain":
            p("      %-22s *** IN THIS DIGEST'S RENDER TABLE AND COMPOSED BY NO"
              % name)
            p("      %-22s *** report-writing call site (%s). Rendering it"
              % ("", fn))
            p("      %-22s *** below would read as coverage of a pass that"
              % "")
            p("      %-22s *** does not run." % "")
            continue
        if e.get("field_mismatch"):
            p("      %-22s *** the harness attaches this pass's report to"
              % name)
            p("      %-22s *** result.%s; this table reads result.%s."
              % ("", chain["fields"].get(e["fn"]), name))
        rep = r.get(name)
        if rep is None:
            p("      %-22s NOT IN THIS REPORT -- the pass was not wired into"
              % name)
            p("      %-22s the run that produced it (%s)" % ("", fn))
            continue
        if not isinstance(rep, dict):
            p("      %-22s MALFORMED (%r)" % (name, type(rep).__name__))
            continue
        failed = rep.get("pass_failed")
        if failed:
            p("      %-22s *** FAILED: %s" % (name, failed))
            p("      %-22s *** identifier: %s"
              % ("", rep.get("pass_failed_identifier", "?")))
            p("      %-22s *** its documents are in PASS-1 FORM. Every other"
              % "")
            p("      %-22s *** number in this report describes a migration"
              % "")
            p("      %-22s *** that did NOT include %s." % ("", fn))
            continue
        if rep.get("ran") is False:
            p("      %-22s did not run (non-V_eta target, or an empty batch)"
              % name)
            continue
        p("      %-22s %s" % (name, fn))
        for key, label in rows:
            if key in rep:
                p("          %10s  %s" % (rep[key], label))
            else:
                # A counter the report does not carry is NOT printed as 0.
                p("          %10s  %s" % ("(absent)", label))
        # The two passes that report an `epoch` figure say which batch they
        # counted, AT the figure. See _render_post_pass_epoch_population.
        if name in ("epoch_mint", "valid_interval_decompose"):
            _render_post_pass_epoch_population(
                name, _int_or_none(rep.get("documents_inspected")), p)
        if name == "epoch_mint":
            _render_probemap_measurement(rep, p)
        if name == "openminds_citations":
            _render_openminds_citations_reading(rep, p)
        if name == "response_parameters_fold":
            _render_response_parameters_reading(rep, p)


def _reading_denominator(rep, key, label, p, when_absent, when_zero):
    """Print a reading block's denominator FIRST, in the three states it has.

    THE THREE STATES, and the first two both leave every counter in the block
    reading `0`, which is why each has to be NAMED rather than left to the
    reader. This is the same shape the session-anchor fold's extent reading
    established (deleted with that pass, DID-matlab #397) and the wording is
    deliberately reused rather than reinvented:

      the counter is ABSENT   the report predates it. UNMEASURED, not zero.
      the counter is 0        the block is VACUOUS: nothing reached the thing
                              being counted. 'The rule could not fire', not
                              'nothing was wrong'.
      the counter is > 0      the numbers mean what they say.

    Returns the int, or None when it is absent or unreadable.
    """
    if key not in rep:
        p("          *** `%s` IS NOT IN THIS REPORT." % key)
        for line in when_absent:
            p("          *** %s" % line)
        p("          *** The quantity is UNMEASURED here. It is not zero.")
        return None
    value = _int_or_none(rep.get(key))
    if value is None:
        p("          *** `%s` is not a number, so the rows above cannot be"
          % key)
        p("          *** read. Treat this block as UNMEASURED.")
        return None
    p("          DENOMINATOR: %d %s" % (value, label))
    if value == 0:
        for line in when_zero:
            p("          *** %s" % line)
    return value


def _render_openminds_citations_reading(rep, p):
    """Say out loud how the openMINDS citation counters should be read.

    Every sentence here is derived from resolveOpenmindsCitations.m and its
    tests. Where the source did not settle a question, the block says so
    rather than filling the slot.
    """
    p("          THE CITATION ASSEMBLY -- the reading of the rows above")
    seen = _reading_denominator(
        rep, "openminds_documents_seen",
        "`openminds` document(s) in the migrated batch", p,
        when_absent=[
            "The pass landed 2026-08-11, so a report from before then carries",
            "no counter of any kind for it.",
        ],
        when_zero=[
            "This corpus holds no openMINDS graph store, so there was nothing",
            "to assemble and EVERY counter above is VACUOUS. That is a fact",
            "about the SAMPLE: the pass's own header records corpus run",
            "31441923369 as 1 graph-without-editor, 1 editor-without-graph and",
            "4 NEITHER. It is not evidence the assembly works or does not.",
            "The METADATA TIER section above counts the same class from the v1",
            "SOURCE census and is the place to look when this is 0.",
        ])
    if not seen:
        return

    # TWO SUMS THAT HOLD BY CONSTRUCTION. Checked rather than asserted in a
    # comment, because a counter that stops moving is exactly how a pass goes
    # quiet while still printing numbers.
    comps = _int_or_none(rep.get("openminds_components_seen"))
    planned = _int_or_none(rep.get("components_planned"))
    noroot = _int_or_none(rep.get("components_without_dataset_version"))
    consumed = _int_or_none(rep.get("components_consumed"))
    withheld = _int_or_none(rep.get("components_withheld"))
    reverted = _int_or_none(rep.get("components_reverted_on_validation"))
    # [metadata editor graph compared with its form] (2026-11-20): a component
    # whose graph matches its form is dropped, a fourth exit; a report from
    # before then has no such counter, read as 0
    dropped = _int_or_none(rep.get("components_dropped_as_derived")) or 0
    if None not in (comps, planned, noroot) and comps != planned + noroot:
        p("          *** components_seen (%d) != planned (%d) + no-root (%d)."
          % (comps, planned, noroot))
        p("          *** Every component takes exactly one of those exits, so")
        p("          *** this is a counter that stopped being incremented.")
    if None not in (planned, consumed, withheld, reverted) \
            and planned != consumed + dropped + withheld + reverted:
        p("          *** planned (%d) != consumed (%d) + withheld (%d) +"
          % (planned, consumed, withheld))
        p("          *** dropped as derived (%d) +" % dropped)
        p("          *** reverted (%d). Same reading: a defect in the pass's"
          % reverted)
        p("          *** bookkeeping, not a fact about this corpus.")

    if withheld:
        p("          *** %d component(s) WITHHELD by the orphan guard. Nothing"
          % withheld)
        p("          *** was consumed and nothing emitted for them: the corpus")
        p("          *** is exactly as pass 1 left it, which is the state it is")
        p("          *** green in. This is a FINDING, not a passthrough")
        p("          *** statistic -- a SURVIVING document references something")
        p("          *** the plan wanted to consume, and consuming it would")
        p("          *** have dangled that document's `openminds_#` edge.")
        reasons = aslist(rep.get("withheld_reasons"))
        if reasons:
            for reason in reasons:
                p("          ***   %s" % reason)
        else:
            p("          ***   (no reason strings in this report -- the pass")
            p("          ***    records one per withheld component, so their")
            p("          ***    absence here is itself worth chasing.)")
    if reverted:
        p("          *** %d component(s) REVERTED ON VALIDATION. A body this"
          % reverted)
        p("          *** pass BUILT failed to validate, so the whole component")
        p("          *** was rolled back -- nothing appended, nothing consumed.")
        p("          *** That is a defect in the build, not in the corpus, and")
        p("          *** `bodies_quarantined` counts the failing bodies.")

    datasets = _int_or_none(rep.get("datasets_emitted"))
    if None not in (datasets, consumed) and datasets != consumed:
        p("          *** datasets_emitted (%d) != components_consumed (%d)."
          % (datasets, consumed))
        p("          *** buildComponent emits exactly one `dataset` per")
        p("          *** consumed component, so these must agree.")

    persons = _int_or_none(rep.get("persons_emitted"))
    p_pres = _int_or_none(rep.get("persons_id_preserved"))
    if None not in (persons, p_pres) and persons != p_pres:
        p("          *** persons_emitted (%d) != persons_id_preserved (%d),"
          % (persons, p_pres))
        p("          *** which cannot happen as the pass is written: a Person")
        p("          *** with no readable base.id is skipped BEFORE either")
        p("          *** counter moves. Read this as the pass having changed,")
        p("          *** and this block's account of it as stale.")
    orgs = _int_or_none(rep.get("organizations_emitted"))
    o_pres = _int_or_none(rep.get("organizations_id_preserved"))
    if None not in (orgs, o_pres) and orgs > o_pres:
        p("          %8d  organization(s) got a FRESH id rather than the"
          % (orgs - o_pres))
        p("                    source document's -- that is what an openMINDS")
        p("                    Organization with no readable base.id produces.")
        p("                    Not a loss; the entity is still emitted and")
        p("                    every relation points at the id it was given.")

    wr = _int_or_none(rep.get("web_resources_emitted"))
    iri = _int_or_none(rep.get("web_resources_from_iri"))
    doi = _int_or_none(rep.get("web_resources_from_doi"))
    if None not in (wr, iri, doi) and iri + doi > wr:
        p("          *** %d fullDocumentation reference(s) were CLASSIFIED"
          % (iri + doi - wr))
        p("          *** (IRI or DOI) and then not emitted, which happens only")
        p("          *** when the source document has no readable base.id. No")
        p("          *** counter of its own names that case; the difference")
        p("          *** between these rows is the only place it shows.")

    consumed_docs = _int_or_none(rep.get("documents_consumed"))
    appended = _int_or_none(rep.get("documents_appended"))
    if None not in (consumed_docs, appended):
        p("          %8d  source document(s) consumed -> %d appended. A LARGE"
          % (consumed_docs, appended))
        p("                    DROP HERE IS EXPECTED AND IS NOT LOSS: one")
        p("                    `person` is assembled from five openMINDS")
        p("                    documents (Person + Affiliation + Organization")
        p("                    + ORCID + ContactInformation).")

    lossy = ("affiliations_beyond_first_dropped",
             "contribution_documents_consumed_without_a_home",
             "data_type_documents_consumed_without_a_home",
             "technique_documents_consumed_without_a_home")
    if all(k in rep for k in lossy):
        total = sum(_int_or_none(rep.get(k)) or 0 for k in lossy)
        p("          %8d  thing(s) consumed with NOWHERE TO PUT THEM (the four"
          % total)
        p("                    LOSSY rows summed). Author ORDER survives as")
        p("                    `order`; the ROLE does not, because `person`")
        p("                    has no role field. This is real loss with a")
        p("                    number on it, and `affiliations_beyond_first_")
        p("                    dropped` is the size of an OPEN team question,")
        p("                    not a defect.")


def _render_response_parameters_reading(rep, p):
    """Say out loud how the #61 resolver's counters should be read.

    THE PAIR IS THE POINT. `leaves_seen: 0` alone is three different findings
    and the pass was built so that the report separates them; a block that
    printed the rows and left the pairing to the reader would put them back
    together.
    """
    p("          THE STIMULUS-RESPONSE FOLD -- the reading of the rows above")
    leaves = _reading_denominator(
        rep, "leaves_seen",
        "harmonic_component calculation(s) in the batch", p,
        when_absent=[
            "The pass landed 2026-08-11, so a report from before then carries",
            "no counter of any kind for it.",
        ],
        when_zero=[
            "No leaf reached the fold, so every INLINE and REFUSAL counter",
            "above is VACUOUS. Read `suppressed_responses_seen` next -- it is",
            "measured independently of the leaves and is NOT vacuous.",
        ])
    if leaves is None:
        return

    with_edge = _int_or_none(rep.get("leaves_with_edge"))
    without = _int_or_none(rep.get("leaves_without_edge"))
    if None not in (with_edge, without) and with_edge + without != leaves:
        p("          *** leaves_with_edge (%d) + leaves_without_edge (%d) !="
          % (with_edge, without))
        p("          *** leaves_seen (%d). Every leaf takes one of those two"
          % leaves)
        p("          *** exits, so this is a counter that stopped moving.")

    suppressed = _int_or_none(rep.get("suppressed_responses_seen"))
    if leaves == 0:
        if suppressed is None:
            p("          *** `suppressed_responses_seen` is absent, so the ONE")
            p("          *** reading that distinguishes 'this corpus has no")
            p("          *** responses' from 'pass 1 suppressed every fold' is")
            p("          *** UNMEASURED. A bare 0 here means neither.")
        elif suppressed > 0:
            p("          *** BLOCKED UPSTREAM, AND THIS IS THE EXPECTED READING")
            p("          *** TODAY. %d v1 `stimulus_response_scalar` document(s)"
              % suppressed)
            p("          *** passed through UNFOLDED because +migrators_j/")
            p("          *** stimulus_response_scalar.m's epoch gate suppresses")
            p("          *** the fold whenever the v1 body has an")
            p("          *** `element_epochid` string and jEpochDocId answers ''")
            p("          *** -- which is every did_v1 document by construction.")
            p("          *** #60 stamping the epoch_id edge is what opens it.")
            p("          *** This is NOT 'nothing to do'.")
        else:
            p("          *** 0 leaves beside 0 suppressed response(s): this")
            p("          *** corpus holds no stimulus responses at all. A")
            p("          *** different fact from the blocked-upstream reading,")
            p("          *** and the two rows exist to keep them apart.")
    else:
        # Jess Haley 2026-10-21 ("b"): the unit of work is the PARAMETERS
        # DOCUMENT (one `method` each), not the response, so the accounting is
        # over parameters documents: each is minted, refused or quarantined.
        minted = _int_or_none(rep.get("methods_minted"))
        seen_p = _int_or_none(rep.get("parameters_documents_seen"))
        doc_refused = None
        parts = [_int_or_none(rep.get(k)) for k in (
            "refused_no_fields", "refused_inline_present",
            "refused_harmonic_mismatch")]
        if None not in parts:
            # refused_unknown_setting (2026-10-27) is absent from older
            # reports, which could not refuse for it: 0 there
            doc_refused = sum(parts) + (
                _int_or_none(rep.get("refused_unknown_setting")) or 0) + (
                # [response computed from the spike times] (2026-11-12):
                # absent from older reports, 0 there
                _int_or_none(rep.get("refused_isspike_disagrees")) or 0)
        quar = _int_or_none(rep.get("fold_quarantined"))
        # [orphaned response settings are an accepted loss] (2026-11-12): a
        # dropped orphan is neither minted nor refused; absent from older
        # reports, 0 there
        dropped = _int_or_none(rep.get("orphans_dropped_identical_twin")) or 0
        if seen_p and minted == 0 and doc_refused == 0 and not quar \
                and not dropped:
            p("          *** %d parameters document(s) seen and NOTHING minted or"
              % seen_p)
            p("          *** refused. That is a")
            p("          *** real defect in resolveResponseParameters, not a corpus fact: a")
            p("          *** parameters document either becomes a method or is")
            p("          *** refused with a reason.")
        if None not in (seen_p, minted, doc_refused, quar):
            residual = seen_p - minted - doc_refused - quar - dropped
            if residual:
                p("          *** %d parameters document(s) neither minted,"
                  % residual)
                p("          *** refused nor quarantined. The pass matches its")
                p("          *** rebuilt bodies back by base.id, so a residual")
                p("          *** here means an id did not come back -- unaccounted")
                p("          *** for, and it should be 0.")

    mismatch = _int_or_none(rep.get("refused_harmonic_mismatch"))
    if mismatch:
        p("          *** %d refusal(s) for freq_response ~= value.harmonic. THIS"
          % mismatch)
        p("          *** IS THE ALARMING ROW OF THE BLOCK. The migrator derives")
        p("          *** the leaf's harmonic from the same field this pass then")
        p("          *** checks, so a disagreement means that writer-derived")
        p("          *** identity has broken somewhere. The fold refuses rather")
        p("          *** than picking a winner, so nothing is lost -- but the")
        p("          *** cause is worth finding before it is read as noise.")

    # THE SHARING READING (formerly the deletion gate). Rendered whether or not
    # anything folded: each parameters document is converted in place into a
    # method document, so referenced/unreferenced says how many methods a
    # response uses -- not what may be deleted.
    seen = _int_or_none(rep.get("parameters_documents_seen"))
    ref_after = _int_or_none(rep.get("parameters_documents_referenced_after"))
    unref = _int_or_none(rep.get("parameters_documents_unreferenced_after"))
    deleted = _int_or_none(rep.get("parameters_documents_deleted"))
    if seen is None:
        p("          *** the conversion denominator is absent, so the")
        p("          *** referenced/unreferenced rows cannot be read.")
        return
    p("          METHOD SHARING: %d parameters document(s) converted in place in this batch" % seen)
    if seen == 0:
        p("          *** 0 seen -- the referenced/unreferenced rows above are")
        p("          *** VACUOUS.")
    elif None not in (ref_after, unref) and ref_after + unref != seen:
        p("          *** referenced (%d) + unreferenced (%d) != seen (%d). The"
          % (ref_after, unref, seen))
        p("          *** walk classifies every parameters document exactly")
        p("          *** once, so this is a counter that stopped moving.")
    elif unref is not None:
        p("          %8d  method document(s) no response uses. Computed by"
          % unref)
        p("                    walking every edge of every document; it is a")
        p("                    reading about sharing, not a deletion gate (the")
        p("                    documents are kept: they ARE the methods now).")
    if deleted:
        p("          *** parameters_documents_deleted is %d and MUST be 0. Each"
          % deleted)
        p("          *** parameters document is converted in place into a method")
        p("          *** document; a non-zero means documents vanished.")


def _collision_split_reading(rep, collisions, pad, p):
    """The within/across/unclassifiable split of a non-zero collision count.

    WHY IT IS PRINTED SEPARATELY FROM THE NUMBER ABOVE. Corpus run 31522068566
    reported 6,414 handle collisions and this file declared the team's
    (experiment, plate, patch) uniqueness directive "refuted on real data". The
    team's reply was "Is it not within-session unique? That's what matters."
    The counter said `..._within_batch` -- BATCH, not session -- and a batch
    spans both Haley sessions, so the claim of refutation was one the
    instrument could not support. This block prints the cut that answers it, or
    says the cut is not in the report.

    THE THREE ARE PRINTED WHOLE, NEVER AS TWO PLUS A SUBTRACTION, and their sum
    is checked against the batch total here rather than assumed: a mismatch
    means a counter stopped moving, which is a defect in the pass and not a
    fact about the corpus.
    """
    within = _int_or_none(rep.get("local_identifier_collisions_within_session"))
    across = _int_or_none(
        rep.get("local_identifier_collisions_across_sessions_only"))
    unclas = _int_or_none(
        rep.get("local_identifier_collisions_unclassifiable_no_session_id"))
    if within is None or across is None or unclas is None:
        p("%s*** THE WITHIN/ACROSS SPLIT IS NOT IN THIS REPORT, so whether" % pad)
        p("%s*** the directive is refuted is UNMEASURED here -- not clean," % pad)
        p("%s*** and not refuted either. A collision between two SESSIONS" % pad)
        p("%s*** does not bear on it; one inside a session does." % pad)
        return
    p("%s*** OF THOSE: %d WITHIN one base.session_id, %d ACROSS sessions"
      % (pad, within, across))
    p("%s*** only, %d UNCLASSIFIABLE (an occurrence with no session id)."
      % (pad, unclas))
    if within + across + unclas != collisions:
        p("%s*** AND THEY DO NOT SUM TO %d. That is a counter that stopped"
          % (pad, collisions))
        p("%s*** moving, not a corpus fact -- the three are a partition by" % pad)
        p("%s*** construction. Do not read either number until it is fixed." % pad)
        return
    if within:
        p("%s*** THE %d WITHIN-SESSION ONE(S) ARE WHAT THE DIRECTIVE IS"
          % (pad, within))
        p("%s*** ABOUT. Two subjects in one session share a handle, and no" % pad)
        p("%s*** session scoping can explain them apart." % pad)
    else:
        p("%s*** NONE OF THEM IS WITHIN A SESSION. The directive holds where" % pad)
        p("%s*** it was meant to: every index in the pass is keyed by" % pad)
        p("%s*** `base.session_id`, and so is NDI's own subject-by-handle" % pad)
        p("%s*** resolver, which reaches the database through" % pad)
        p("%s*** ndi.session.database_search. Not a refutation." % pad)
    if unclas:
        p("%s*** THE %d UNCLASSIFIABLE ONE(S) ARE NOT A THIRD VERDICT -- they"
          % (pad, unclas))
        p("%s*** are collisions nobody can place, and both mint sites are" % pad)
        p("%s*** supposed to refuse a session-less row before forming a" % pad)
        p("%s*** handle. A non-zero here means one of them stopped." % pad)


def _int_or_none(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return None


# How pass 1 routed each body (the report key keeps its old name,
# `legacy_ndi_document`). did2.convert.v1_to_v2 routes every v1 body by its
# raw v1 class to exactly one of these, or quarantines it, or fails before
# routing; the rename pass (universalRenames) that once came first is deleted
# ([migrators read raw v1], Jess Haley, 2026-10-26). (report key, label), in
# the order v1_to_v2 tries them.
ROUTES = [
    ("bodies_skipped_already_target", "already a v2 document"),
    ("bodies_read_raw_v1", "read raw v1 by its migrator (rawV1Classes)"),
    ("bodies_carried_no_migrator",
     "carried whole, no migrator (noMigratorCarryRows)"),
    ("bodies_handed_to_later_step",
     "handed on to its later step (ensemble, generic_file)"),
    ("bodies_carried_parent_only",
     "a superclass-only class standing alone, carried (carry-100)"),
    ("bodies_no_migrator_quarantined",
     "no migrator and no recorded decision: QUARANTINED"),
    ("bodies_unreached", "failed before routing"),
]


def render_legacy_ndi_document(r, out):
    """Render pass 1's routing table, denominator first.

    PRINTED WHENEVER THE KEY IS PRESENT, all-zero rows included: a zero row
    says no body took that route, and an absent row would read the same as an
    unmeasured one. The routes partition `bodies_total`; when they do not sum
    to it the block SAYS SO rather than rendering a breakdown that does not add
    up. A report written while the rename pass still ran (it carries
    `bodies_reaching_universal_renames`) is named as such: its routes are not
    this table's.
    """
    p = lambda s="": out.append(s)
    L = r.get("legacy_ndi_document")
    if not L:
        return
    if "bodies_reaching_universal_renames" in L:
        p("  pass-1 routing: this report predates the deletion of the rename "
          "pass; %s of %s bod(ies) reached universalRenames"
          % (L.get("bodies_reaching_universal_renames", "?"),
             L.get("bodies_total", "?")))
        return
    p("  pass-1 routing: %s bod(ies)" % L.get("bodies_total", "?"))
    total = 0
    unmeasured = []
    for key, label in ROUTES:
        v = _int_or_none(L.get(key))
        if v is None:
            unmeasured.append(key)
            p("      %8s  %s" % ("--", label))
        else:
            total += v
            p("      %8d  %s" % (v, label))
    den = _int_or_none(L.get("bodies_total"))
    if unmeasured:
        p("      *** NOT MEASURED: %s" % ", ".join(unmeasured))
    elif den is not None and total != den:
        p("      *** THE ROUTES DO NOT PARTITION THE BATCH: %d summed, %d "
          "bod(ies)." % (total, den))
    if L.get("bodies_handed_to_later_step"):
        p("      of those handed on: %s checked against the NDI template, %s "
          "NOT CHECKED (no template set), %s carried malformed (carry-100)"
          % (L.get("later_step_template_checked", "?"),
             L.get("later_step_template_not_checked", "?"),
             L.get("later_step_carried_malformed", "?")))
    p("      %8s  held an `ndi_document` block beside `base` (read as `base`)"
      % L.get("ndi_document_block_seen", "?"))


# --- THE OTHER HALF OF THE GATE: ORPHAN depends_on EDGES ------------------
#
# THE CORPUS GATE IS STATED EVERYWHERE IN THIS PROJECT AS "0 quarantine + 0
# orphans" -- DID-schema/CLAUDE.md puts it in exactly those words. This digest
# has rendered the quarantine half since it was written and has NEVER rendered
# the orphan half, in any run. The last full census (run 31522068566, job
# 93917442013) prints `quarantined: 0  fragments: 0` and the string "orphan"
# appears in its output only inside prose and inside openMINDS's
# `components_withheld (orphan guard)` counter, which counts something else
# entirely. So every "0 quarantine + 0 orphans" ever quoted from a digest has
# quoted one measurement and one silence.
#
# THE NUMBER EXISTS AND -- UNTIL 2026-08-12 -- WAS NOT IN THE ARTIFACT THIS
# DIGEST READS. `did2.validate.references` returns `orphan_count`,
# `edges_examined`, `total_docs` and an `orphans` row per dangling edge;
# `runCorpusDiscovery` calls it and hard-asserts `orphan_count == 0`. But it
# called it ~65 lines AFTER `writeCorpusReport` had already written the
# *-summary.json, and `writeCorpusReport` persisted no orphan field at all --
# so the figure reached the runner's log and died there.
#
# THE WIRING IS NOW BUILT (V_eta_OPEN_WORK.md #101): the sweep is computed
# ABOVE `writeCorpusReport`, stashed on `result.reference_integrity`, and
# persisted. THE THREE PARAGRAPHS ABOVE ARE KEPT IN THE PAST TENSE RATHER THAN
# DELETED, because the ABSENT branch below is not dead code and a reader needs
# to know what an absence means. IT HAS THREE CAUSES NOW, and they are
# different findings:
#
#   * `testCorpusPRED` STILL never calls `did2.validate.references` at any
#     point. The corpus we hard-gate on is not orphan-checked even in its log,
#     so PRED renders NOT MEASURED. That is the gap #101 named and it is NOT
#     closed by persisting the count -- there is no count on that path to
#     persist. It is a MATLAB change, deliberately not made with the wiring.
#   * a report written by a run that PREDATES the wiring carries no block. Run
#     31556573159 (`326eb9b`) was in flight while this was written and its
#     artifacts are in exactly that state.
#   * the sweep itself threw. That block IS persisted, carrying `audit_failed`,
#     so "the instrument broke" and "this corpus never ran it" are told apart
#     rather than sharing one silence.
#
# THIS BLOCK THEREFORE PRINTS "ABSENT", LOUDLY, RATHER THAN NOT PRINTING. An
# instrument that omits a counter it cannot find is indistinguishable from one
# reporting a zero, which is the failure this whole file exists to remove.
#
# AN ORPHAN IS NOT AN EMPTY EDGE, and the two must never stand in for each
# other. `+did2/+validate/references.m:90` SKIPS an edge whose document_id is
# empty (`if isempty(documentId), continue;`) -- that is why `mustBeNonEmpty`
# on a `depends_on` is decorative, and why the empty-required-edge census above
# says nothing whatever about dangling references. One is "the edge is blank",
# the other is "the edge names a document that is not there".
#
# THE BLOCK IS FOUND BY SHAPE, NOT BY NAME, and it stays that way now that the
# harness does persist one. Guessing a key name and reporting ABSENT when the
# guess missed would be `demo_ndi` again -- a query against a string the input
# has never contained, reported as a fact about the input. Any top-level object
# carrying `orphan_count` is rendered, whatever it is called, and the key's
# name is printed so the reader knows what was read. (The harness calls it
# `reference_integrity`; this digest does not require that and must not.)
ORPHAN_MARKER_FIELD = "orphan_count"

# A FAILED sweep has no `orphan_count` to be found by, so it names ITSELF: the
# harness stamps the block with the instrument that produced it. That keeps the
# failure case discoverable by shape exactly like the success case, instead of
# falling back to a key-name guess for the one branch where the reader most
# needs a reason.
REFERENCE_AUDIT_NAME = "did2.validate.references"

# The shape `did2.validate.references` actually returns. Rendered in this
# order: both denominators before the finding, per Rule 5.
ORPHAN_BLOCK_ROWS = [
    ("total_docs", "document(s) inspected  <- DENOMINATOR"),
    ("edges_examined", "NON-EMPTY depends_on edge(s) examined  <- DENOMINATOR"),
    ("orphan_count", "ORPHAN(S): edge names a document not in the batch"),
    # a sharded run's session context (DID-matlab tools/shard_corpus.py): an
    # edge to a session ANOTHER shard holds. Not an orphan, and not hidden in
    # the resolved edges either; a report older than the field prints absent.
    ("context_resolved_count",
     "  edge(s) RESOLVED IN ANOTHER SHARD (session context; not orphans)"),
]


def _orphan_keys_by_name(r):
    """Top-level keys whose NAME mentions an orphan, for the absent message.

    Reported so "no such counter" and "a counter is here in a shape this
    digest does not render" are different output. Name-matching is used ONLY
    to describe an absence, never to decide that one exists.
    """
    if not isinstance(r, dict):
        return []
    return sorted(k for k in r if isinstance(k, str) and "orphan" in k.lower())


def _reference_audit_failed(r):
    """A block that NAMES itself as this audit and reports that it failed.

    Found BY SHAPE like the success case -- the block carries `audit` set to
    the instrument's own name -- so a broken instrument and a corpus that never
    ran one are different output rather than one shared silence. Returns
    (key, message), or (None, None) when no such block is present.
    """
    for k, v in sorted(r.items()):
        if (isinstance(v, dict) and v.get("audit") == REFERENCE_AUDIT_NAME
                and "audit_failed" in v):
            return k, v["audit_failed"]
    return None, None


def orphan_block(r):
    """Find one report's reference-integrity block BY SHAPE. Absent is not 0."""
    if not isinstance(r, dict):
        return {"measured": False, "key": None,
                "why": "the report itself is malformed (%s)" % type(r).__name__}
    found = [(k, v) for k, v in sorted(r.items())
             if isinstance(v, dict) and ORPHAN_MARKER_FIELD in v]
    if len(found) > 1:
        return {"measured": False, "key": None,
                "why": "%d top-level key(s) carry `%s` (%s) and the digest "
                       "will not choose between them"
                       % (len(found), ORPHAN_MARKER_FIELD,
                          ", ".join(k for k, _v in found))}
    if found:
        key, block = found[0]
    elif ORPHAN_MARKER_FIELD in r:
        key, block = "<top level>", r
    else:
        failedKey, msg = _reference_audit_failed(r)
        if failedKey is not None:
            return {"measured": False, "key": failedKey, "audit_failed": True,
                    "why": "the reference-integrity sweep FAILED (%s)" % msg}
        return {"measured": False, "key": None, "absent": True,
                "named": _orphan_keys_by_name(r),
                "why": "no top-level object in this report carries `%s`"
                       % ORPHAN_MARKER_FIELD}
    n = block.get(ORPHAN_MARKER_FIELD)
    if not isinstance(n, int) or isinstance(n, bool):
        return {"measured": False, "key": key,
                "why": "`%s.%s` is not a number (%s)"
                       % (key, ORPHAN_MARKER_FIELD, type(n).__name__)}
    return {"measured": True, "key": key, "block": block, "orphans": n}


def _orphan_rows(block):
    """Aggregate dangling edges to (class.edge -> count).

    PREFERS `orphan_rows` -- the COMPLETE aggregate the harness persists --
    over counting the `orphans` array, which is a CAPPED SAMPLE (JH alone
    carries >900k edges, so an unbounded array would put a
    multi-hundred-megabyte artifact in exactly the failing run whose report you
    need). Counting the sample while the complete table sits beside it would
    understate every row in that run: a truncation reported as a count, which
    is how a report starts lying.

    Falls back to `orphans` so a report written by an older harness -- or by
    anything else that returns the raw `did2.validate.references` shape -- still
    renders. Both paths go through aslist: jsonencode emits a 1-element struct
    array as a bare object.
    """
    rows = {}
    for o in aslist(block.get("orphan_rows")):
        if not isinstance(o, dict):
            continue
        key, n = o.get("key"), o.get("count")
        if isinstance(key, str) and isinstance(n, int) and not isinstance(n, bool):
            rows[key] = rows.get(key, 0) + n
    if rows:
        return rows
    for o in aslist(block.get("orphans")):
        if not isinstance(o, dict):
            continue
        key = "%s.%s" % (o.get("doc_class", "?"), o.get("edge_name", "?"))
        rows[key] = rows.get(key, 0) + 1
    return rows


def _orphan_absent_note(p, indent, plural):
    """Say what is missing, why it is not a zero, and what would change it."""
    p("%s*** THIS IS NOT A ZERO, AND IT IS NOT A CLEAN RESULT. It is the" % indent)
    p("%s*** HALF OF THE GATE THAT WAS NOT MEASURED HERE. The gate this" % indent)
    p("%s*** project quotes is '0 quarantine + 0 orphans'; the quarantine" % indent)
    p("%s*** half is printed above, and for this report the orphan half is" % indent)
    p("%s*** missing rather than clean." % indent)
    p("%sTHE WIRING EXISTS AS OF 2026-08-12: runCorpusDiscovery computes" % indent)
    p("%s`did2.validate.references` ABOVE writeCorpusReport and persists it as" % indent)
    p("%s`reference_integrity`. So an absence now has three causes, and they" % indent)
    p("%sare different findings -- do not read it as one:" % indent)
    p("%s  (1) testCorpusPRED NEVER CALLS did2.validate.references, at any" % indent)
    p("%s      point. PRED is hard-gated and has no orphan figure even in its" % indent)
    p("%s      log, so there is nothing on that path to persist. Persisting" % indent)
    p("%s      the count did NOT close this; it is a MATLAB change still open." % indent)
    p("%s  (2) the report was written by a run PREDATING the wiring." % indent)
    p("%s  (3) the sweep threw -- but that case persists a block carrying" % indent)
    p("%s      `audit_failed` and prints its reason, so if you are reading" % indent)
    p("%s      this line without one, it was not (3)." % indent)
    p("%sNOT THE SAME FACT AS AN EMPTY EDGE: `references.m:90` SKIPS an edge" % indent)
    p("%swhose document_id is empty, so the empty-required-edge census above" % indent)
    p("%scannot substitute for %s." % (indent, plural))


def _orphan_sample_note(p, block, orphans, indent):
    """Announce the cap on the `orphans` array, rather than truncating quietly.

    The harness persists at most `orphan_sample_cap` raw entries and the
    COMPLETE per-row aggregate beside them. Silence here would let a reader
    count the sample and quote it as the finding.
    """
    shown = block.get("orphans_shown")
    if not isinstance(shown, int) or isinstance(shown, bool):
        return
    if not isinstance(orphans, int) or shown >= orphans:
        return
    cap = block.get("orphan_sample_cap")
    p("%s*** the `orphans` array is a CAPPED SAMPLE: %d of %d shown%s."
      % (indent, shown, orphans,
         (" (cap %d)" % cap) if isinstance(cap, int)
         and not isinstance(cap, bool) else ""))
    p("%s*** the row counts below are read from `orphan_rows`, the COMPLETE"
      % indent)
    p("%s*** aggregate, so they are NOT truncated -- do not recount the" % indent)
    p("%s*** sample and quote that instead." % indent)


def render_reference_integrity(r, out):
    """Render one corpus's orphan count -- or say ABSENT, in as many words."""
    p = lambda s="": out.append(s)
    m = orphan_block(r)
    if not m["measured"]:
        p("  ORPHAN depends_on EDGES: *** NOT MEASURED IN THIS REPORT ***")
        p("      %s." % m["why"])
        if m.get("audit_failed"):
            # The instrument broke. That is a DIFFERENT finding from a corpus
            # that never ran it, and the reason above is the whole reason the
            # harness persists a block on the failure path at all.
            p("      *** THE SWEEP RAN AND THREW. This is an INSTRUMENT")
            p("      *** FAILURE, not a corpus that skipped the check and not")
            p("      *** a zero. The orphan gate below still asserted on")
            p("      *** whatever the harness had; fix the sweep before")
            p("      *** reading any orphan figure from this run.")
            p("      NOT THE SAME FACT AS AN EMPTY EDGE: `references.m:90`")
            p("      skips an edge whose document_id is empty, so the")
            p("      empty-required-edge census above cannot substitute for it.")
            return
        named = m.get("named")
        if named:
            p("      A key whose NAME mentions an orphan IS present (%s) and"
              % ", ".join(named))
            p("      is not in a shape this digest renders. That is a wiring "
              "mismatch,")
            p("      not an absent measurement -- look at it.")
        _orphan_absent_note(p, "      ", "one")
        return
    block = m["block"]
    p("  ORPHAN depends_on EDGES (the second half of the corpus gate), read")
    p("  from `%s`:" % m["key"])
    _ea_rows(block, ORPHAN_BLOCK_ROWS, out, indent="      ")
    examined = block.get("edges_examined")
    if isinstance(examined, int) and examined == 0:
        p("      *** 0 EDGES EXAMINED -- the sweep looked at nothing, so the")
        p("      *** orphan count above is VACUOUS rather than clean.")
    p("      NOT the empty-required-edge census above: `references.m:90` skips")
    p("      an edge whose document_id is empty, so the two counters can never")
    p("      substitute for one another.")
    _orphan_sample_note(p, block, m["orphans"], "      ")
    rows = _orphan_rows(block)
    if rows:
        for key, n in sorted(rows.items(), key=lambda kv: (-kv[1], kv[0]))[:15]:
            p("      %8d  %s" % (n, key))
    elif m["orphans"]:
        p("      (%d orphan(s) counted and no `orphans` row array to name them)"
          % m["orphans"])


def rollup_reference_integrity(reports, out):
    """Cross-corpus orphan total -- or the absence of one, said once, loudly."""
    p = lambda s="": out.append(s)
    measured, unmeasured = [], []
    totals = {"total_docs": 0, "edges_examined": 0, ORPHAN_MARKER_FIELD: 0}
    rows = {}
    edge_addends, orphan_addends = [], []
    ctx_addends = []
    for i, r in enumerate(reports):
        name = str((r or {}).get("corpus") or "report #%d" % (i + 1))
        m = orphan_block(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        for key in totals:
            try:
                totals[key] += int(m["block"].get(key) or 0)
            except (TypeError, ValueError):
                pass
        ctx_addends.append(_int_or_none(m["block"].get("context_resolved_count")))
        edge_addends.append(
            (name, _int_or_none(m["block"].get("edges_examined")) or 0))
        orphan_addends.append((name, m["orphans"]))
        for key, n in _orphan_rows(m["block"]).items():
            rows[key] = rows.get(key, 0) + n

    p("")
    p("  ORPHAN depends_on EDGES -- THE SECOND HALF OF THE '0 quarantine + 0")
    p("  orphans' GATE. An orphan is an edge naming a document that is not in")
    p("  the batch; an EMPTY edge is skipped by the validator and counted")
    p("  elsewhere. Never quote one for the other.")
    p("      DENOMINATOR: %d corpus report(s); %d carried an orphan count, "
      "%d did not" % (len(reports), len(measured), len(unmeasured)))
    if unmeasured:
        p("      NOT MEASURED in: %s" % ", ".join(unmeasured))
    if not measured:
        p("      *** NO REPORT IN THIS RUN CARRIES AN ORPHAN COUNT AT ALL.")
        _orphan_absent_note(p, "      ", "them")
        return
    if unmeasured:
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure.")
    # resolved in another shard: summed only when every measured report
    # carries it, else printed absent (an absent count is never a 0)
    if ctx_addends and all(v is not None for v in ctx_addends):
        totals["context_resolved_count"] = sum(ctx_addends)
    _ea_rows(totals, ORPHAN_BLOCK_ROWS, out, indent="        ")
    # THE ADDENDS, NAMED, and the counter they came from NAMED with them --
    # the rule the silent-loss rollup exists to enforce. That total was once
    # recorded 26 documents light because one corpus's `migrated_count` was
    # read for its `inspected`, two lines apart in the same block. This block
    # has the identical hazard: `edges_examined`, `total_docs` and
    # `orphan_count` sit three lines apart and only one of them is the
    # denominator for the finding.
    p("      addends -- `edges_examined`, NOT `total_docs` and NOT "
      "`orphan_count`:")
    p("      %s = %d"
      % (" + ".join("%s %d" % (n, v) for n, v in edge_addends) or "(none)",
         totals["edges_examined"]))
    p("      addends -- `orphan_count`, the finding:")
    p("      %s = %d"
      % (" + ".join("%s %d" % (n, v) for n, v in orphan_addends) or "(none)",
         totals[ORPHAN_MARKER_FIELD]))
    if totals["edges_examined"] == 0:
        p("      *** 0 EDGES EXAMINED ACROSS EVERY MEASURED CORPUS. The sweep")
        p("      *** looked at nothing, so the orphan total is VACUOUS rather")
        p("      *** than clean -- 'untested', not '0 orphans'.")
    p("      %d orphan(s) across %d row(s)" % (sum(rows.values()), len(rows)))
    for key, n in sorted(rows.items(), key=lambda kv: (-kv[1], kv[0])):
        p("      %8d  %s" % (n, key))
    if not rows:
        p("      (none)")


# --- EPOCH-STRING RETENTION: DID A did_v1 EPOCH ID SURVIVE MIGRATION? ------
#
# `did2.validate.epochStringRetention` compares the (session, epoch-string)
# pairs on the did_v1 SIDE against the pairs still reachable after migration --
# either still spelled out on a migrated document, or turned into an `epoch`
# document by `did2.convert.epochMint`. It is the only instrument here that
# SUBTRACTS one side from the other, which is the only shape of measurement
# that can see a migrator which reads a field and simply does not write it.
# Every other counter inspects one side and looks for something MALFORMED.
#
# It was wired into both corpus-report producers at e9ef734, sited after every
# batch post-pass (so `retained_as_epoch_document` is read after epochMint has
# minted -- beside silentLoss in pass 1 it would be 0 by construction), and
# persisted by `writeCorpusReport` as `epoch_string_retention`. Which is where
# it stopped: the number lands in the artifact JSON and in the per-corpus log
# and NOT in this rollup, the same write-only condition `epoch_mint` and
# `session_anchor_fold` were in before their blocks landed here.
#
# THREE READING RULES, and they are not generic:
#
#   (1) THE DENOMINATOR IS `v1_pairs`, and `v1_classes_inspected` beside
#       `v1_classes_with_string` is the CLASS-level one. `pairs_dropped: 0`
#       with `v1_pairs: 0` is VACUOUS, not clean -- no v1 document in the
#       corpus carried an epoch string at all. Those two readings print
#       identically without the denominator, so the two counts print together
#       on one line here rather than in a column a reader can lose.
#   (2) `v1_by_class` IS WHERE "0 OF 0" LIVES. `vmspikefit` and `pyraview`
#       drop the string BY CONSTRUCTION (both migrators build new bodies and
#       never copy the `epochid` block), so their ABSENCE from the table means
#       "this corpus holds no such document", NOT "the drop is fixed". Both
#       get a printed row either way, per corpus and in the rollup.
#   (3) `v1_declined` is EXCLUDED from the denominator on purpose
#       (`syncrule_mapping`'s endpoint strings), and the output says so, so a
#       source this reader will not read can neither inflate the retention
#       rate nor be quietly forgotten.
#
# NOT ROWS. `ran` is a LINE, because false there means the instrument returned
# before reading anything and that is not a count. `dropped_by_v1_class` is a
# struct keyed by MANGLED class name carrying the same fact as
# `v1_by_class.pairs_dropped`; it is used as a CROSS-CHECK between two
# derivations of one number and never rendered as a second table.
ESR_DENOMINATOR_ROWS = [
    ("v1_documents_inspected", "v1 document(s) handed in  <- DENOMINATOR"),
    ("v1_documents_unreadable", "  UNREADABLE (counted, never dropped)"),
    ("migrated_documents_inspected", "migrated document(s) handed in"),
    ("migrated_documents_unreadable", "  UNREADABLE"),
]

ESR_RETENTION_ROWS = [
    ("retained_as_string", "RETAINED: still spelled out on a migrated document"),
    ("retained_as_epoch_document", "RETAINED: became a minted `epoch` document"),
    ("retained_total", "RETAINED: the union (a pair may be both)"),
    ("pairs_dropped", "DROPPED  <-- the number this instrument exists for"),
    ("epoch_documents_seen", "`epoch` document(s) in the migrated batch"),
]

# The two classes the 19-class survey says drop the string by construction.
# A row is printed for each whether or not the corpus holds one, because
# "absent from this sample" and "measured and clean" are the reading this
# whole block exists to keep apart.
ESR_KNOWN_DROPPERS = ("vmspikefit", "pyraview")


def epoch_string_retention(r):
    """Read one report's epoch-string retention block, or say why not.

    Four NOT-MEASURED conditions, each distinct from a zero and from each
    other -- absent / malformed / the audit threw / it returned before reading
    anything. `ran: false` is the one that matters most: a struct of zeros
    from an instrument that never read a document is not a clean corpus.
    """
    if not isinstance(r, dict):
        return {"measured": False,
                "why": "the report itself is malformed (%s)" % type(r).__name__}
    esr = r.get("epoch_string_retention")
    if esr is None:
        return {"measured": False,
                "why": "this report carries no `epoch_string_retention` block "
                       "-- the instrument was not wired into the run that "
                       "produced it"}
    if not isinstance(esr, dict):
        return {"measured": False,
                "why": "the `epoch_string_retention` block is malformed (%s)"
                       % type(esr).__name__}
    if "audit_failed" in esr:
        return {"measured": False,
                "why": "the retention audit FAILED (%s)" % esr["audit_failed"]}
    if not esr.get("ran"):
        return {"measured": False, "block": esr,
                "why": "it DID NOT RUN -- the instrument returned before "
                       "reading anything, which is not a clean zero"}
    return {"measured": True, "block": esr}


def _esr_int(block, key):
    try:
        return int(block.get(key) or 0)
    except (TypeError, ValueError):
        return None


def _esr_class_rows(block):
    """`v1_by_class` as a list of dicts, tolerating MATLAB's 1-row object."""
    return [c for c in aslist(block.get("v1_by_class")) if isinstance(c, dict)]


def _esr_dropper_line(p, indent, name, row, corpora=None):
    """One known-dropper row, printed present or absent. Absence is named."""
    where = "" if corpora is None else "  [%s]" % ", ".join(corpora)
    if row is None:
        p("%s%-30s 0 of 0 INSPECTED -- no such document carrying an epoch "
          "string%s" % (indent, name, "" if corpora is None else " anywhere"))
        p("%s%-30s in this sample. NOT a measured zero." % (indent, ""))
        return
    p("%s%-30s MEASURED: %s dropped of %s pair(s) carried%s"
      % (indent, name, row.get("pairs_dropped", "?"),
         row.get("distinct_pairs", "?"), where))


def render_epoch_string_retention(r, out):
    """Render one corpus's epoch-string retention. Denominators first."""
    p = lambda s="": out.append(s)
    p("  EPOCH-STRING RETENTION (report-only): did a did_v1 epoch id survive?")
    m = epoch_string_retention(r)
    if not m["measured"]:
        p("      NOT MEASURED -- %s." % m["why"])
        p("      No count is printed. A corpus that could not be measured and")
        p("      a corpus that measured a ZERO are different facts and must")
        p("      not print identically.")
        return
    b = m["block"]
    p("      ran: %s" % b.get("ran"))
    _ea_rows(b, ESR_DENOMINATOR_ROWS, out, indent="      ")
    # THE TWO CLASS COUNTS ON ONE LINE, deliberately. `v1_classes_with_string`
    # alone cannot distinguish "no class carried a string" from "no class was
    # inspected", and separating them into two rows is how that gets lost.
    p("      v1 classes: %s inspected, %s of them carried an epoch string"
      % (b.get("v1_classes_inspected", "(absent)"),
         b.get("v1_classes_with_string", "(absent)")))
    p("      v1 strings: %s document(s) carried one, %s string(s) read, "
      "%s distinct (session,string) pair(s)  <- THE DENOMINATOR"
      % (b.get("v1_documents_with_string", "(absent)"),
         b.get("v1_strings_read", "(absent)"),
         b.get("v1_pairs", "(absent)")))
    for s in aslist(b.get("v1_by_source")):
        if isinstance(s, dict):
            p("          %-38s %6s doc(s)  %6s distinct string(s)"
              % (s.get("source", "?"), s.get("documents", "?"),
                 s.get("distinct_strings", "?")))
    p("      declined (syncrule_mapping endpoints, out of scope by design): "
      "%s hit(s), %s distinct -- EXCLUDED FROM THE DENOMINATOR"
      % (b.get("v1_declined", "(absent)"),
         b.get("v1_declined_distinct", "(absent)")))
    if _esr_int(b, "v1_classes_inspected") == 0:
        p("      *** 0 CLASSES INSPECTED -- the class denominator is empty, so")
        p("      *** every per-class figure below is vacuous.")
    if _esr_int(b, "v1_pairs") == 0:
        p("      *** 0 OF 0 PAIRS -- NO v1 DOCUMENT IN THIS CORPUS CARRIED AN")
        p("      *** EPOCH STRING. Every retention figure below is VACUOUS,")
        p("      *** not clean: `pairs_dropped: 0` beside `v1_pairs: 0` means")
        p("      *** the instrument had nothing to lose.")
    _ea_rows(b, ESR_RETENTION_ROWS, out, indent="      ")
    rows = _esr_class_rows(b)
    p("      BY v1 CLASS (dropped / pairs carried). A pair carried by two")
    p("      classes is counted against BOTH, so this column does NOT sum to")
    p("      `pairs_dropped` above:")
    if not rows:
        p("          (no class carried an epoch string -- see the 0-of-0 line)")
    for c in sorted(rows, key=lambda c: (-(_esr_int(c, "pairs_dropped") or 0),
                                         str(c.get("class_name", "")))):
        p("          %-42s %6s dropped of %6s pair(s) carried, %6s doc(s)"
          % (c.get("class_name", "?"), c.get("pairs_dropped", "?"),
             c.get("distinct_pairs", "?"),
             c.get("documents_with_string", "?")))
    # THE CROSS-CHECK. `dropped_by_v1_class` and the column above are two
    # derivations of one fact, computed in two loops in the MATLAB. When they
    # disagree, that disagreement IS the signal and nothing else would show it.
    named = b.get("dropped_by_v1_class")
    if isinstance(named, dict):
        n_named = len(named)
        n_dropping = sum(1 for c in rows if (_esr_int(c, "pairs_dropped") or 0) > 0)
        if n_named != n_dropping:
            p("          *** THE TWO PER-CLASS DERIVATIONS DISAGREE:")
            p("          *** `dropped_by_v1_class` names %d class(es), the"
              % n_named)
            p("          *** table above shows %d with a non-zero drop. One of"
              % n_dropping)
            p("          *** them has drifted; do not take either as the answer.")
        else:
            p("          (%d class(es) with a non-zero drop; both derivations "
              "agree)" % n_named)
    by_name = dict((str(c.get("class_name")), c) for c in rows)
    p("      THE TWO KNOWN DROPPERS, printed present or absent:")
    for name in ESR_KNOWN_DROPPERS:
        _esr_dropper_line(p, "          ", name, by_name.get(name))
    for d in aslist(b.get("dropped_detail"))[:10]:
        if isinstance(d, dict):
            classes = d.get("v1_classes")
            if isinstance(classes, list):
                classes = ", ".join(str(x) for x in classes)
            p("          e.g. session %s / epoch \"%s\" (carried by: %s)"
              % (d.get("session_id", "?"), d.get("epoch_string", "?"),
                 classes if classes else "?"))


def rollup_epoch_string_retention(reports, out):
    """Cross-corpus retention rollup: SUM the pairs, UNITE the class table.

    THE UNION IS NOT A SUM, and this digest already carries a live example of
    what happens when the two are confused: `relaxed_classes` sums to 7 across
    the six corpora while the cross-corpus union is 3, because a rollup that
    adds per-corpus DISTINCT counts counts every overlap twice. The block
    above prints a `***` warning about exactly that. So `v1_by_class` is
    UNITED on `class_name` here, its distinct-pair columns are reported PER
    CORPUS beside the corpora that produced them, and nothing distinct is
    added up.

    `v1_pairs` and `pairs_dropped` ARE summed, and the reason is a property of
    the key rather than a convenience: a pair is (session_id, string), the
    session id is a document id, and no two corpora share one -- so the pair
    sets are disjoint by construction and the sum is the distinct count. That
    is an assumption about the corpora and it is written down here so it can
    be checked rather than inherited.
    """
    p = lambda s="": out.append(s)
    measured, unmeasured = [], []
    totals = dict((k, 0) for k, _l in
                  ESR_DENOMINATOR_ROWS + ESR_RETENTION_ROWS)
    totals["v1_pairs"] = 0
    totals["v1_documents_with_string"] = 0
    totals["v1_strings_read"] = 0
    totals["v1_declined"] = 0
    # class_name -> {"corpora": [...], "documents_with_string": int,
    #                "per_corpus": [(corpus, dropped, carried)]}
    union = {}
    disagreed = []
    for i, r in enumerate(reports):
        name = str((r or {}).get("corpus") or "report #%d" % (i + 1))
        m = epoch_string_retention(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        b = m["block"]
        for key in totals:
            v = _esr_int(b, key)
            if v is not None:
                totals[key] += v
        rows = _esr_class_rows(b)
        named = b.get("dropped_by_v1_class")
        if isinstance(named, dict):
            n_dropping = sum(1 for c in rows
                             if (_esr_int(c, "pairs_dropped") or 0) > 0)
            if len(named) != n_dropping:
                disagreed.append("%s (names %d, table shows %d)"
                                 % (name, len(named), n_dropping))
        for c in rows:
            cn = str(c.get("class_name", "?"))
            u = union.setdefault(cn, {"corpora": [], "documents_with_string": 0,
                                      "per_corpus": []})
            u["corpora"].append(name)
            docs = _esr_int(c, "documents_with_string")
            if docs is not None:
                u["documents_with_string"] += docs
            u["per_corpus"].append((name, c.get("pairs_dropped", "?"),
                                    c.get("distinct_pairs", "?")))

    p("")
    p("  EPOCH-STRING RETENTION -- did a did_v1 epoch id survive migration?")
    p("  The only instrument here that SUBTRACTS one side from the other. A")
    p("  migrator that reads a field and does not write it is malformed by no")
    p("  counter and smaller than its input; nothing else can see that.")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable retention "
      "block, %d did not" % (len(reports), len(measured), len(unmeasured)))
    if unmeasured:
        p("      NOT MEASURED in: %s" % ", ".join(unmeasured))
    if not measured:
        p("      *** NO REPORT IN THIS RUN CARRIED A RETENTION BLOCK. There is")
        p("      *** nothing to total. This is NOT '0 pairs were dropped' -- it")
        p("      *** is 'the subtraction was never performed on these corpora'.")
        return
    if unmeasured:
        p("      *** the totals below are sums over %d corpora, not %d -- do"
          % (len(measured), len(reports)))
        p("      *** not quote them as a whole-corpus figure.")
    _ea_rows(totals, ESR_DENOMINATOR_ROWS, out, indent="        ")
    p("      v1 strings: %d document(s) carried one, %d string(s) read, "
      "%d (session,string) pair(s)  <- THE DENOMINATOR"
      % (totals["v1_documents_with_string"], totals["v1_strings_read"],
         totals["v1_pairs"]))
    p("      declined and EXCLUDED from that denominator: %d hit(s)"
      % totals["v1_declined"])
    if totals["v1_pairs"] == 0:
        p("      *** 0 PAIRS ACROSS EVERY MEASURED CORPUS. `pairs_dropped: %d`"
          % totals["pairs_dropped"])
        p("      *** beside `v1_pairs: 0` is VACUOUS, not clean -- no v1")
        p("      *** document in this sample carried an epoch string at all.")
    _ea_rows(totals, ESR_RETENTION_ROWS, out, indent="        ")
    if disagreed:
        p("      *** PER-CLASS DERIVATIONS DISAGREE in: %s. `dropped_by_v1_class`"
          % ", ".join(disagreed))
        p("      *** and the `pairs_dropped` column are two derivations of one")
        p("      *** fact; a disagreement is the signal, not a rounding detail.")
    p("      BY v1 CLASS -- A UNION ON `class_name`, NOT A SUM. Distinct-pair")
    p("      counts are per corpus and are NOT added: adding per-corpus")
    p("      distinct counts is what makes `relaxed_classes` read 7 where the")
    p("      union is 3, two blocks above.")
    p("          DENOMINATOR: %d distinct class(es) carried an epoch string in "
      "the union, over %d readable report(s)" % (len(union), len(measured)))
    if not union:
        p("          (no class carried an epoch string in any measured corpus)")
    for cn in sorted(union):
        u = union[cn]
        p("          %-42s seen in: %s" % (cn, ", ".join(sorted(set(u["corpora"])))))
        p("          %-42s %d doc(s) with a string (summed); dropped/carried: %s"
          % ("", u["documents_with_string"],
             ", ".join("%s %s/%s" % t for t in u["per_corpus"])))
    p("      THE TWO KNOWN DROPPERS, printed present or absent:")
    for name in ESR_KNOWN_DROPPERS:
        u = union.get(name)
        if u is None:
            _esr_dropper_line(p, "          ", name, None, corpora=[])
            continue
        p("          %-30s MEASURED in %s -- dropped/carried: %s"
          % (name, ", ".join(sorted(set(u["corpora"]))),
             ", ".join("%s %s/%s" % t for t in u["per_corpus"])))


# --- CENSUS COUNTERS (2026-12-30) -------------------------------------------
# Report-only counts over each corpus's migrated documents, written by
# did2.unittest.helpers.censusCounters into `census_counters`. Printed FIRST per
# corpus, each as "count / denominator". A report without the block, or a
# counter the run could not measure, prints NOT MEASURED -- never 0. Nothing
# here adds a failure condition or changes a verdict.

def _cc_frac(blk, num, den):
    """'n / d' from blk, or NOT MEASURED when either is absent."""
    if not isinstance(blk, dict) or num not in blk or den not in blk:
        return "NOT MEASURED"
    return "%s / %s" % (blk[num], blk[den])


def census_counters(r):
    """The report's `census_counters` block: a dict, or None when absent."""
    cc = r.get("census_counters")
    return cc if isinstance(cc, dict) else None


def render_census_counters(r, out):
    p = lambda s="": out.append(s)
    cc = census_counters(r)
    p("  CENSUS COUNTERS (report only; count / denominator):")
    if cc is None:
        p("    NOT MEASURED: this report carries no census_counters block")
        return
    for k in ("audit_failed", "not_measured"):
        if k in cc:
            p("    %s: %s" % ("AUDIT FAILED" if k == "audit_failed" else "NOT MEASURED",
                              cc[k]))
            return
    p("    documents inspected: %s (unreadable %s, a counter threw on %s)"
      % (cc.get("documents_inspected", "?"), cc.get("documents_unreadable", "?"),
         cc.get("documents_count_failed", "?")))
    if cc.get("documents_inspected") == 0:
        p("    *** 0 documents inspected: every count below is vacuous")
    p("    epoch entities indexed: %s  <- what [1]'s framing and [3]'s output counts key on"
      % cc.get("epoch_entities_indexed", "NOT MEASURED"))
    if cc.get("epoch_entities_indexed") == 0 and cc.get("documents_inspected"):
        p("    *** 0 epochs indexed: the epoch-keyed counts below are vacuous, not 0")
    rel = cc.get("relation_epoch_id")
    p("    [1] directed_relation carrying epoch_id: %s"
      % _cc_frac(rel, "with_epoch_id", "directed_relations_inspected"))
    p("        member of carrying epoch_id: %s; member of framed (frame_id) by an epoch: %s"
      % (_cc_frac(rel, "member_of_with_epoch_id", "member_of_total"),
         _cc_frac(rel, "member_of_framed_by_epoch", "member_of_total")))
    p("    [2] rig file-format assertions with a role (EMPTY:0000600): %s"
      % _cc_frac(cc.get("rig_file_format_roles"), "with_role", "format_assertions_total"))
    g = cc.get("epoch_groups") if isinstance(cc.get("epoch_groups"), dict) else {}
    b = g.get("before") if isinstance(g.get("before"), dict) else None
    a = g.get("after") if isinstance(g.get("after"), dict) else None
    if b is None or "not_measured" in b:
        p("    [3] epoch groups BEFORE: NOT MEASURED%s"
          % ((" (%s)" % b["not_measured"]) if b else ""))
    else:
        p("    [3] epoch groups BEFORE: %s v1 epoch holdings of %s rig setup(s) "
          "<- DENOMINATOR; %s setup(s) held in 2+ epochs, holding %s epoch(s)"
          % (b.get("wiring_setup_epochs", "NOT MEASURED"),
             b.get("wiring_rig_setups", "NOT MEASURED"),
             b.get("wiring_setups_multi_epoch", "NOT MEASURED"),
             b.get("wiring_setup_epochs_shared", "NOT MEASURED")))
    if a is None:
        p("        epoch groups AFTER: NOT MEASURED")
    else:
        p("        epoch groups AFTER: %s group(s) minted, %s membership(s) minted; "
          "in the output %s epoch group(s), %s epoch membership(s)"
          % (a.get("wiring_epoch_groups_minted", "NOT MEASURED"),
             a.get("wiring_group_memberships", "NOT MEASURED"),
             a.get("epoch_groups_in_output", "NOT MEASURED"),
             a.get("epoch_memberships_in_output", "NOT MEASURED")))
    ls = cc.get("lightsheet_levels")
    p("    [4] light-sheet levels (sampled_body with a STATO:0000039 statistic; "
      "%s sampled_body inspected): STATO:0000151 %s; NCIT:C25564 %s"
      % (ls.get("sampled_bodies_inspected", "?") if isinstance(ls, dict) else "?",
         _cc_frac(ls, "with_STATO_0000151", "level_bodies_with_statistic"),
         _cc_frac(ls, "with_NCIT_C25564", "level_bodies_with_statistic")))
    cs = cc.get("coordinate_system_reference_point")
    p("    [5] coordinate_system.reference_point absent: %s; NCIT:C179711: %s"
      % (_cc_frac(cs, "reference_point_absent", "coordinate_systems_total"),
         _cc_frac(cs, "reference_point_C179711", "coordinate_systems_total")))
    d4 = cc.get("d4_fit_entries")
    if isinstance(d4, dict) and "not_measured" not in d4 and "compared" in d4:
        p("    [6] D4 fit entries differing: %s" % _cc_frac(d4, "differing", "compared"))
    else:
        p("    [6] D4 fit entries identical across calculators: NOT MEASURED%s"
          % ((" (%s)" % d4["not_measured"]) if isinstance(d4, dict)
             and "not_measured" in d4 else ""))


def render_report(r, out):
    """Render one corpus report. Raises on malformed input; the caller isolates."""
    p = lambda s="": out.append(s)

    p("")
    p("--- %s ---" % r.get("corpus", "(unnamed)"))
    p("  total=%s  migrated=%s  quarantine=%s"
      % (r.get("total", "?"), r.get("migrated_count", "?"),
         r.get("quarantine_count", "?")))
    # FIRST per corpus, and isolated: a malformed block must not cost the
    # corpus the rest of its digest (report only).
    try:
        render_census_counters(r, out)
    except Exception as exc:
        p("  CENSUS COUNTERS: RENDER FAILED (%s)" % exc)
    # IMMEDIATELY BESIDE THE QUARANTINE COUNT, because the gate is quoted as
    # one thing -- "0 quarantine + 0 orphans" -- and for every run to date this
    # digest has printed the first half and nothing at all about the second.
    # Absent prints as ABSENT here rather than not printing.
    render_reference_integrity(r, out)

    sl = r.get("silent_loss") or {}
    if "audit_failed" in sl:
        p("  silent-loss: AUDIT FAILED (%s)" % sl["audit_failed"])
    elif sl:
        # total_docs FIRST and unconditionally. Without the denominator, a
        # census that inspected nothing and one that found nothing wrong print
        # identically -- see the module docstring.
        td = sl.get("total_docs", "?")
        p("  silent-loss: inspected %s doc(s), skipped %s"
          % (td, sl.get("skipped_docs", "?")))
        if td == 0:
            p("  *** total_docs=0 -- THE CENSUS INSPECTED NOTHING. The counts")
            p("  *** below are vacuous; do NOT read them as a clean result.")
        elif isinstance(td, int) and sl.get("skipped_docs", 0) == td:
            p("  *** every document was skipped -- counts below are vacuous.")
        p("  silent-loss: %s empty required edge(s), %s vacuous required field(s)"
          % (sl.get("empty_dependency_count", "?"),
             sl.get("vacuous_field_count", "?")))
        for e in aslist(sl.get("empty_required_dependency"))[:10]:
            p("      %8s  %s.%s" % (e.get("count", "?"),
                                    e.get("class_name", "?"),
                                    e.get("edge_name", "?")))
        for f in aslist(sl.get("vacuous_required_field"))[:10]:
            p("      %8s  %s / %s.%s" % (f.get("count", "?"),
                                         f.get("class_name", "?"),
                                         f.get("block", "?"),
                                         f.get("field_name", "?")))
        # The family-count number, printed UNCONDITIONALLY like the two above.
        # It was measured and written into the report from the first run, and
        # then never rendered -- so the one thing standing between it and a
        # decision was that nobody could see it without downloading an
        # artifact. That is the same write-only condition this whole file
        # exists to remove, one field further down.
        p("  silent-loss: %s edge-family cardinality violation(s)"
          % sl.get("family_violation_count", "?"))
        # DID-matlab #399: what the cardinality check looked at, printed
        # unconditionally; a report without the block says so.
        cdn = sl.get("cardinality_denominator")
        if isinstance(cdn, dict):
            p("      DENOMINATOR: %s doc(s) declaring a numbered family checked; "
              "%s (class, family) pair(s); %s (document, family) check(s)"
              % (cdn.get("docs_checked", "?"), cdn.get("families_declared", "?"),
                 cdn.get("family_checks", "?")))
            if cdn.get("family_checks") == 0:
                p("      *** no document declares a numbered family, so the rule")
                p("      *** COULD NOT FIRE. Zero above means 'untested', not"
                  " 'clean'.")
        else:
            p("      DENOMINATOR: NOT REPORTED (this report carries no "
              "cardinality_denominator; the zero is 'not measured')")
        for v in aslist(sl.get("family_count_violation"))[:10]:
            p("      %8s  %s.%s  declared %s, found %s"
              % (v.get("count", "?"), v.get("class_name", "?"),
                 v.get("edge_name", "?"), v.get("declared", "?"),
                 v.get("found", "?")))
        # #52. A uniqueness violation is a DIFFERENT fact from a cardinality
        # one -- the count is legal and the members are indistinguishable --
        # so it gets its own line and its own denominators. Those denominators
        # are not decoration: this counter has four ways to read zero (the
        # rule fired and found nothing / no document carried two members / the
        # targets were not in the batch / the referents declare no clock), and
        # only the numbers below tell them apart.
        ud = sl.get("uniqueness_denominator") or {}
        p("  silent-loss: %s family-uniqueness violation(s)"
          % sl.get("family_uniqueness_violation_count", "?"))
        p("      DENOMINATOR: %s famil(ies) declare a uniqueness rule; "
          "%s doc-family pair(s) carry a member, %s carry MORE THAN ONE"
          % (ud.get("families_declared", "?"),
             ud.get("docs_with_family", "?"),
             ud.get("docs_multi_member", "?")))
        p("      DENOMINATOR: %s member(s) examined -- %s resolved, "
          "%s unresolved (target not in batch), %s with no key on the referent"
          % (ud.get("members_examined", "?"), ud.get("members_resolved", "?"),
             ud.get("members_unresolved", "?"), ud.get("members_no_key", "?")))
        p("      DENOMINATOR: compared on %s CURIE(s) and %s label(s) "
          "(labels because the NDIC clock terms are unminted -- #67)"
          % (ud.get("members_keyed_by_node", "?"),
             ud.get("members_keyed_by_name", "?")))
        if ud.get("docs_multi_member") == 0:
            p("      *** no document carries two members of a governed family,")
            p("      *** so the rule COULD NOT FIRE. Zero above means"
              " 'untested', not 'clean'.")
        for v in aslist(sl.get("family_uniqueness_violation"))[:10]:
            p("      %8s  %s.%s  two members share %s = %s"
              % (v.get("count", "?"), v.get("class_name", "?"),
                 v.get("edge_name", "?"), v.get("unique_by", "?"),
                 v.get("key", "?")))

    if "fragment_count" in r:
        fc = r["fragment_count"]
        p("  FRAGMENTS: %s migration(s) emitted only scaffolding%s"
          % (fc, "  <-- payload dropped, invisible to every other counter" if fc else ""))
        for k, v in sorted((r.get("fragment_by_class") or {}).items(),
                           key=lambda kv: -kv[1])[:15]:
            p("      %8s  %s" % (v, k))

    if "unconverted_count" in r:
        p("  unconverted: %s document(s) returned unchanged" % r["unconverted_count"])
        for k, v in sorted((r.get("unconverted_by_class") or {}).items(),
                           key=lambda kv: -kv[1])[:15]:
            p("      %8s  %s" % (v, k))

    render_legacy_ndi_document(r, out)

    sc = r.get("source_census") or {}
    if "audit_failed" in sc:
        p("  v1 source census: AUDIT FAILED (%s)" % sc["audit_failed"])
    elif sc:
        # The three pre-build measurements. DENOMINATOR FIRST, same rule as the
        # silent-loss block above and for the same reason.
        std = sc.get("total_docs", "?")
        p("  v1 source census: read %s v1 doc(s), %s unreadable"
          % (std, sc.get("skipped_docs", "?")))
        if std == 0:
            p("  *** total_docs=0 -- THE SOURCE CENSUS READ NOTHING. Everything")
            p("  *** below is vacuous; do NOT quote it as a measurement.")
        else:
            p("      epoch ids: %s doc(s) carry one, %s distinct"
              % (sc.get("docs_with_epoch_id", "?"),
                 sc.get("distinct_epoch_ids", "?")))
            for e in aslist(sc.get("epoch_id_by_prefix")):
                p("          %-16s %6s distinct  %8s doc(s)"
                  % (e.get("prefix", "?"), e.get("distinct_ids", "?"),
                     e.get("doc_count", "?")))
            # THE EPOCH GROUPING HAZARD. One `epoch` per distinct id string is
            # correct only where the string is unique per epoch;
            # `whole_session_<ref>` is minted per ELEMENT and would fuse.
            p("      grouping hazard: %s synthetic (whole_session_) id(s), "
              "%s id(s) spanning >1 session"
              % (sc.get("synthetic_epoch_id_count", "?"),
                 sc.get("cross_session_epoch_id_count", "?")))
            for x in aslist(sc.get("synthetic_epoch_ids"))[:5]:
                p("          would fuse %4s element span(s): %s"
                  % (x.get("distinct_elements", "?"), x.get("epoch_id", "?")))
            p("      session documents: %s   (distinct base.session_id: %s)"
              % (sc.get("session_doc_count", "?"),
                 sc.get("distinct_session_ids", "?")))
            if sc.get("session_doc_count") == 0:
                p("      *** NONE -- a REQUIRED `relative_to` would have no")
                p("      *** referent in this corpus.")
            p("      stimulation approaches: %s doc(s) over %s epoch(s)"
              % (sc.get("approach_doc_count", "?"),
                 sc.get("approach_epochs", "?")))
            for d in aslist(sc.get("subjects_per_approach_epoch")):
                p("          %4s subject(s): %6s epoch(s)"
                  % (d.get("n_subjects", "?"), d.get("n_epochs", "?")))
            if sc.get("approach_doc_count"):
                p("          %s approach epoch(s) with NO presentation document"
                  % sc.get("approach_epochs_no_presentation", "?"))
            # WHY THE TWO SIDES DO NOT MEET. Rendered whenever either exists:
            # Dab has 635 approaches and 1,242 presentations sharing NO epoch
            # id, and the pooled prefix histogram cannot say why because it
            # mixes every class together.
            if sc.get("approach_doc_count") or sc.get("presentation_doc_count"):
                if "approach_presentation_shared_epochs" in sc:
                    p("          epoch ids carried by BOTH classes: %s"
                      % sc["approach_presentation_shared_epochs"])
                for label, key in (("approach", "approach_epoch_prefixes"),
                                   ("presentation", "presentation_epoch_prefixes")):
                    tally = aslist(sc.get(key))
                    if not tally:
                        continue
                    p("          %s epoch ids by prefix:" % label)
                    for t in tally:
                        p("            %-16s %4s distinct  %6s doc(s)"
                          % (t.get("prefix", "?"), t.get("n_distinct", "?"),
                             t.get("n_docs", "?")))

    render_ndi_required(r, out)
    # DIRECTLY AFTER the NDI-required block and BEFORE the time-reference one,
    # because this is the general case of what those two measure specifically.
    # `docs_multi_member` three screens down is the SAME QUESTION asked of three
    # declared families; this one is asked of every family a document carries,
    # and reading the narrow answer without the wide one beside it is how the
    # wide question came to be recorded as unmeasured.
    render_edge_arity(r, out)
    render_entity_requires(r, out)
    render_kind_statements(r, out)
    render_dose_ingredients(r, out)
    render_relation_endpoints(r, out)
    render_relation_terms(r, out)
    render_rig_file_patterns(r, out)
    render_dimension_terms(r, out)
    render_unnamed_rigs(r, out)
    render_stimulus_control_edges(r, out)
    render_carry_register_rows(r, out)
    render_do_filter_contradictions(r, out)
    render_tuning_response_variable(r, out)
    render_tuning_axis_naming(r, out)
    # DIRECTLY AFTER the silent-loss block, and specifically after its
    # family-uniqueness lines: the two are the #52 pair and a reader compares
    # them. "The uniqueness rule fired and found nothing" and "the regime the
    # rule governs is occupied and nobody has named its edges" are different
    # facts about the same families, and separating them across three screens
    # is how the first one got quoted as if it were both.
    render_time_reference_families(r, out)
    render_epoch_association(r, out)
    # Immediately after, and never separated from it: the epoch-association
    # block's `epoch` counts are the ones that were being read beside the mint's
    # without anything saying they came from different batches.
    render_epoch_populations(r, out)
    # Immediately after the epoch populations, because that is what makes it
    # readable: `retained_as_epoch_document` and `epoch_documents_seen` count
    # the same minted documents those figures do, and the retention block is
    # sited after every batch post-pass precisely so they are commensurable.
    render_epoch_string_retention(r, out)
    render_metadata_tier(r, out)
    render_post_passes(r, out)

    for q in aslist(r.get("quarantine_reasons"))[:5]:
        p("  quarantine: %5s [%s] %s" % (q.get("count", "?"),
                                         q.get("class_name", "?"),
                                         str(q.get("reason", ""))[:90]))


def find_reports(reports_dirs):
    """Find every *-summary.json under each root in reports_dirs, at ANY depth.

    Return (chosen_paths, all_paths, dirs_walked).

    SEVERAL ROOTS because MATLAB's pwd during a corpus run is not fixed:
    `test-corpus.yml` downloads artifacts into `corpus-reports/` while
    `test-code.yml` runs the corpora in-process and they land in
    `tests/corpus-reports/`. That second workflow's digest step has been
    printing "NO CORPUS REPORTS FOUND" for the same reason, one directory off.
    A root that does not exist is reported, not fatal.

    RECURSIVE ON PURPOSE. The reports are written to `<pwd>/corpus-reports/`
    and MATLAB's pwd during a corpus run is `tests/`, so the report lands at
    `tests/corpus-reports/<NAME>-summary.json`. `upload-artifact` given two
    search paths takes their LEAST COMMON ANCESTOR as the artifact root -- the
    repo root -- so the zip carries `tests/corpus-reports/...`, and
    `download-artifact --path corpus-reports` unpacks it to
    `corpus-reports/tests/corpus-reports/...`. Run #3 (31315510527) downloaded
    5 artifacts, 10 files, and matched ZERO with the old one-level glob:

        Total of 5 artifact(s) downloaded
        NO CORPUS REPORTS FOUND (corpus-reports/*-summary.json)
        With the provided path, there will be 10 files uploaded

    Depth is an artifact-plumbing detail and must never again decide whether
    the census is seen. Duplicates (the same corpus found at two depths, which
    the two-path upload can produce) collapse to the shallowest path, and the
    collapse is REPORTED rather than silently applied.
    """
    all_paths, dirs_walked = [], 0
    for reports_dir in reports_dirs:
        for root, _dirs, names in os.walk(reports_dir):
            dirs_walked += 1
            for name in names:
                if name.endswith("-summary.json"):
                    all_paths.append(os.path.join(root, name))
    all_paths.sort()

    by_name, chosen = {}, []
    for path in all_paths:
        key = os.path.basename(path)
        if key in by_name:
            continue
        by_name[key] = path
        chosen.append(path)
    chosen.sort(key=lambda p: (os.path.basename(p), p))
    return chosen, all_paths, dirs_walked


def rollup(reports, out):
    """Sum the headline counters ACROSS corpora, with the denominator first.

    WHY THIS EXISTS
    ---------------
    Every number in this digest is per-corpus, and the number that actually gets
    quoted -- in a plan document, in a commit message, in CLAUDE.md -- is the
    TOTAL. Until now that total was produced by a human reading six blocks and
    adding them up, and the record shows what that costs:

      * The empty-required-edge table was written down as "12,296 documents,
        three classes" and stood for months. It was 26,406 across six, and the
        three it named were the three SMALLEST. The two largest rows were in the
        same report the three came from; nobody had read past the daq family.
      * The next re-derivation, on 2026-08-09, was right -- but only because
        someone re-summed it by hand a second time, and it had to carry a
        standing note telling the next reader to do it again.

    A total that must be recomputed by hand from a report is a total that goes
    stale silently, because nothing compares it to anything. So the digest
    computes it.

    The DENOMINATOR comes first and unconditionally, per the standing rule: how
    many corpora went into the sum, and how many of them actually carried the
    field being summed. A total over four corpora and a total over six are
    different facts and must not print identically -- which is exactly the
    failure mode that made "0 empty edges" believable while `silentLoss` was
    reading nothing.
    """
    p = lambda s="": out.append(s)

    edges, fields, families, uniques = {}, {}, {}, {}
    # #52 rollup denominators, summed the same way the counts are.
    uni_den = {"docs_with_family": 0, "docs_multi_member": 0,
               "members_examined": 0, "members_resolved": 0,
               "members_unresolved": 0, "members_no_key": 0,
               "members_keyed_by_node": 0, "members_keyed_by_name": 0}
    # #63 rollup denominators (DID-matlab #399), and how many reports carried
    # them: a report written before silentLoss emitted the block is "not
    # reported", never a zero.
    card_den = {"docs_checked": 0, "families_declared": 0, "family_checks": 0}
    card_den_reports = 0
    inspected = 0
    addends = []
    quarantine = 0
    fragments = 0
    with_silent_loss = 0
    for i, r in enumerate(reports):
        sl = r.get("silent_loss") or {}
        try:
            quarantine += int(r.get("quarantine_count") or 0)
        except (TypeError, ValueError):
            pass
        try:
            fragments += int(r.get("fragment_count") or 0)
        except (TypeError, ValueError):
            pass
        if not sl or "audit_failed" in sl:
            continue
        with_silent_loss += 1
        try:
            n = int(sl.get("total_docs") or 0)
            inspected += n
            addends.append((str(r.get("corpus") or "report #%d" % (i + 1)), n))
        except (TypeError, ValueError):
            pass
        for e in aslist(sl.get("empty_required_dependency")):
            key = "%s.%s" % (e.get("class_name", "?"), e.get("edge_name", "?"))
            edges[key] = edges.get(key, 0) + int(e.get("count") or 0)
        for f in aslist(sl.get("vacuous_required_field")):
            key = "%s / %s.%s" % (f.get("class_name", "?"), f.get("block", "?"),
                                  f.get("field_name", "?"))
            fields[key] = fields.get(key, 0) + int(f.get("count") or 0)
        for v in aslist(sl.get("family_count_violation")):
            key = "%s.%s" % (v.get("class_name", "?"), v.get("edge_name", "?"))
            families[key] = families.get(key, 0) + int(v.get("count") or 0)
        for v in aslist(sl.get("family_uniqueness_violation")):
            key = "%s.%s  (%s = %s)" % (v.get("class_name", "?"),
                                        v.get("edge_name", "?"),
                                        v.get("unique_by", "?"),
                                        v.get("key", "?"))
            uniques[key] = uniques.get(key, 0) + int(v.get("count") or 0)
        ud = sl.get("uniqueness_denominator") or {}
        for k in uni_den:
            try:
                uni_den[k] += int(ud.get(k) or 0)
            except (TypeError, ValueError):
                pass
        cdn = sl.get("cardinality_denominator")
        if isinstance(cdn, dict):
            card_den_reports += 1
            for k in card_den:
                try:
                    card_den[k] += int(cdn.get(k) or 0)
                except (TypeError, ValueError):
                    pass

    p("")
    p("=" * 72)
    p("ACROSS ALL CORPORA")
    p("=" * 72)
    p("  DENOMINATOR: %d corpus report(s) summed; %d carried a readable "
      "silent-loss audit; %d document(s) inspected in total"
      % (len(reports), with_silent_loss, inspected))
    # THE ADDENDS, NAMED. A total whose inputs are three screens up gets
    # re-derived by hand, and a hand re-derivation picks up the wrong line.
    # It already has: 562,422 was recorded in DID-schema/CLAUDE.md for corpus
    # run 31415147934, and 562,422 is EXACTLY the six `inspected` figures with
    # corpus B's `migrated_count` (13,778) substituted for its `inspected`
    # (13,804) -- the two numbers sit two lines apart in B's block. The true
    # sum is 562,448. (That run predates this rollup entirely, so the figure
    # could only have been hand-summed.) Printing the addends beside the total,
    # and naming which counter they are, makes that substitution visible
    # instead of a 26-document discrepancy nobody can source.
    p("      addends -- silent-loss `inspected`, NOT `migrated` and NOT "
      "`total`:")
    p("      %s = %d"
      % (" + ".join("%s %d" % (name, n) for name, n in addends) or "(none)",
         inspected))
    if with_silent_loss != len(reports):
        p("  *** %d report(s) contributed NO silent-loss numbers. The totals"
          % (len(reports) - with_silent_loss))
        p("  *** below are sums over %d corpora, not %d -- do not quote them"
          % (with_silent_loss, len(reports)))
        p("  *** as a whole-corpus figure.")
    p("  quarantined: %d       fragments: %d" % (quarantine, fragments))
    # THE OTHER HALF OF THE GATE, on the line after the half we have always
    # printed. It renders ABSENT when nothing carries it, which is the state
    # every run to date has been in.
    rollup_reference_integrity(reports, out)

    for label, table in (("EMPTY REQUIRED EDGES", edges),
                         ("VACUOUS REQUIRED FIELDS", fields),
                         ("EDGE-FAMILY CARDINALITY VIOLATIONS", families),
                         ("EDGE-FAMILY UNIQUENESS VIOLATIONS", uniques)):
        total = sum(table.values())
        p("")
        p("  %s: %d document(s) across %d row(s)" % (label, total, len(table)))
        if table is families:
            # DID-matlab #399: the cardinality table's denominator, printed
            # first and unconditionally, as the uniqueness table's is. Summed
            # families_declared counts a (class, family) pair once PER
            # CORPUS, so it is labelled as a sum.
            p("      DENOMINATOR: %d of %d silent-loss report(s) carried a "
              "cardinality denominator"
              % (card_den_reports, with_silent_loss))
            p("      DENOMINATOR: %d document(s) declaring a numbered family "
              "checked; %d (document, family) check(s); %d (class, family) "
              "pair(s), summed over corpora"
              % (card_den["docs_checked"], card_den["family_checks"],
                 card_den["families_declared"]))
            if card_den_reports < with_silent_loss:
                p("      *** %d report(s) carried NO cardinality denominator:"
                  % (with_silent_loss - card_den_reports))
                p("      *** their part of the zero is 'not measured'.")
            if card_den["family_checks"] == 0:
                p("      *** NOTHING IN REACH DECLARES A NUMBERED FAMILY, or no")
                p("      *** report said what it checked. The rule could not")
                p("      *** fire; the zero is 'untested', not 'clean'.")
        if table is uniques:
            # The uniqueness row set is the one where an empty table is
            # AMBIGUOUS, so its denominators print beside it rather than three
            # screens up in the per-corpus blocks.
            p("      DENOMINATOR: %d doc-family pair(s) carried a member, "
              "%d carried MORE THAN ONE"
              % (uni_den["docs_with_family"], uni_den["docs_multi_member"]))
            p("      DENOMINATOR: %d member(s) examined -- %d resolved, "
              "%d unresolved, %d with no key on the referent"
              % (uni_den["members_examined"], uni_den["members_resolved"],
                 uni_den["members_unresolved"], uni_den["members_no_key"]))
            p("      DENOMINATOR: %d compared on a CURIE, %d on a label"
              % (uni_den["members_keyed_by_node"],
                 uni_den["members_keyed_by_name"]))
            if uni_den["docs_multi_member"] == 0:
                p("      *** NOTHING IN REACH CARRIES TWO MEMBERS OF A")
                p("      *** GOVERNED FAMILY. The rule could not fire; the")
                p("      *** zero is 'untested', not 'clean'.")
        for key, n in sorted(table.items(), key=lambda kv: (-kv[1], kv[0])):
            p("      %8d  %s" % (n, key))
        if not table:
            p("      (none)")

    # Immediately after the four tables above, and never merged into them: the
    # last of those is EDGE-FAMILY UNIQUENESS VIOLATIONS, whose zero the digest
    # already annotates as 'untested, not clean'. This block is what says
    # whether the regime that rule governs is occupied at all.
    rollup_time_reference_families(reports, out)
    rollup_legacy_ndi_document(reports, out)
    rollup_ndi_required(reports, out)
    # Immediately after it, for the reason the per-corpus renderer sits there:
    # the EDGE-FAMILY UNIQUENESS table above annotates its own zero as
    # 'untested, not clean' because it is gated on `referent_unique_by`. This
    # block is the ungated form of the same question, and separating them is
    # how the narrow zero got quoted as if it were the wide one.
    rollup_edge_arity(reports, out)
    rollup_epoch_association(reports, out)
    # RETURNS FINDINGS, unlike every other rollup here. A cross-corpus
    # disagreement between figures that count the same `epoch` documents over
    # the same batch is the one thing in this digest that is a claim about the
    # migration rather than about the reports, so it exits non-zero.
    findings = rollup_epoch_populations(reports, out)
    # Directly after the epoch populations, for the reason the per-corpus
    # renderer sits there: these are the same minted `epoch` documents.
    rollup_epoch_string_retention(reports, out)
    rollup_metadata_tier(reports, out)
    rollup_post_passes(reports, out)
    return findings


def rollup_legacy_ndi_document(reports, out):
    """Cross-corpus total of pass 1's routing table, denominator first.

    A report without the routing counters (none at all, or one written while
    the rename pass still ran) contributes nothing and is NAMED, never summed
    as a zero.
    """
    p = lambda s="": out.append(s)
    keys = ["bodies_total"] + [k for k, _ in ROUTES] + ["ndi_document_block_seen"]
    totals = dict((k, 0) for k in keys)
    carried, missing = 0, []
    for i, r in enumerate(reports):
        L = r.get("legacy_ndi_document")
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        if not L or "bodies_reaching_universal_renames" in L:
            missing.append(name)
            continue
        carried += 1
        for k in keys:
            totals[k] += _int_or_none(L.get(k)) or 0
    p("")
    p("  PASS-1 ROUTING")
    p("      DENOMINATOR: %d of %d report(s) carried the routing counters; "
      "%d bod(ies)" % (carried, len(reports), totals["bodies_total"]))
    if missing:
        p("      *** NOT SUMMED (no routing counters in the report): %s"
          % ", ".join(missing))
    if carried == 0:
        p("      *** nothing to sum.")
        return
    for k, label in ROUTES:
        p("      %8d  %s" % (totals[k], label))
    p("      %8d  held an `ndi_document` block beside `base` (read as `base`)"
      % totals["ndi_document_block_seen"])


def rollup_metadata_tier(reports, out):
    """Cross-corpus metadata tier: does ANY corpus have the graph and no editor?

    THE QUESTION THIS ANSWERS. `metadata_editor` and the openMINDS dataset
    graph are written by two independent NDI code paths (see METADATA_TIER
    above), and only the first has a migrator that produces the dataset /
    person / funding / publication tier. Whether the split actually occurs in
    real data is a per-corpus co-occurrence, so it cannot be read off any
    single corpus's block -- which is why the buckets below NAME their corpora
    rather than only counting them.

    The denominator is how many reports carried a readable v1 source census,
    printed before any count, and the corpora that carried none are named. A
    corpus missing from the measurement and a corpus contributing a zero are
    the two readings this whole block exists to keep apart.
    """
    p = lambda s="": out.append(s)

    measured, unmeasured = [], []
    totals = dict((cls, 0) for cls in METADATA_TIER_CLASSES)
    extras = {}
    source_docs = 0
    buckets = {"BOTH": [], "GRAPH WITHOUT EDITOR": [],
               "EDITOR WITHOUT GRAPH": [], "NEITHER": []}
    emitted_totals = dict((cls, 0) for cls in METADATA_TIER_EMITTED)
    with_by_class = 0

    for i, r in enumerate(reports):
        name = str(r.get("corpus") or "report #%d" % (i + 1))
        if isinstance(r.get("by_class"), dict):
            with_by_class += 1
            index = normalised_class_index(r["by_class"])
            for cls in METADATA_TIER_EMITTED:
                emitted_totals[cls] += class_count(index, cls)
        m = metadata_tier(r)
        if not m["measured"]:
            unmeasured.append("%s (%s)" % (name, m["why"]))
            continue
        measured.append(name)
        source_docs += m["source_total"]
        for cls in METADATA_TIER_CLASSES:
            totals[cls] += m["counts"][cls]
        for key, n in m["extras"].items():
            extras[key] = extras.get(key, 0) + n
        buckets[m["verdict"]].append(name)

    p("")
    p("  METADATA TIER (metadata_editor vs the openMINDS dataset graph)")
    p("      DENOMINATOR: %d corpus report(s); %d carried a readable v1 source "
      "census, %d did not; %d v1 source doc(s) read in total"
      % (len(reports), len(measured), len(unmeasured), source_docs))
    if unmeasured:
        p("      *** NOT MEASURED in: %s" % ", ".join(unmeasured))
        p("      *** the totals below are sums over %d corpora, not %d."
          % (len(measured), len(reports)))
    if not measured:
        p("      (nothing to total -- no corpus contributed a source census)")
        return

    for cls in METADATA_TIER_CLASSES:
        p("      %8d  %s" % (totals[cls], cls))
    for key, n in sorted(extras.items(), key=lambda kv: (-kv[1], kv[0])):
        p("      %8d  %s   <- ANOTHER openminds_* class, not in the expected "
          "list" % (n, key))

    p("      CO-OCCURRENCE over the %d measured corpus/corpora:" % len(measured))
    for verdict in ("BOTH", "GRAPH WITHOUT EDITOR", "EDITOR WITHOUT GRAPH",
                    "NEITHER"):
        names = buckets[verdict]
        p("      %8d  %-22s %s"
          % (len(names), verdict, ", ".join(names) if names else "--"))
    if buckets["GRAPH WITHOUT EDITOR"]:
        p("      *** %d corpus/corpora carry the openMINDS dataset graph with NO"
          % len(buckets["GRAPH WITHOUT EDITOR"]))
        p("      *** metadata_editor document. Their authors, funding and")
        p("      *** publications have NO migrator and migrate nowhere.")
        p("      *** The corpora are a SAMPLE: this is what these %d measured"
          % len(measured))
        p("      *** corpora hold, not a bound on how often the split occurs.")

    if with_by_class != len(reports):
        p("      migrated dataset tier: %d of %d report(s) carried a by_class"
          % (with_by_class, len(reports)))
    p("      migrated dataset tier (from the MIGRATED-OUTPUT by_class): %s"
      % ", ".join("%s=%d" % (cls, emitted_totals[cls])
                  for cls in METADATA_TIER_EMITTED))


def rollup_post_passes(reports, out):
    """Cross-corpus post-pass coverage: did each pass run EVERYWHERE?

    THE FAILURE THIS DETECTS. A batch pass wired into some call sites and not
    others is worse than one wired nowhere: the corpus goes green while another
    path does something else, and nothing in a per-corpus block says so, because
    each block only reports on itself. The equivalent at the data level is a
    pass present in four reports out of six -- which reads as perfectly healthy
    four times and is invisible twice.

    So the coverage line is the DENOMINATOR here, printed before any total: how
    many reports were summed, and how many carried each pass. A pass whose
    presence count is not the report count gets a *** banner naming the corpora
    that lack it.

    THE EXPECTED SET IS DERIVED, not read off POST_PASSES. This function's
    headline used to say "%d expected in a V_eta run" with POST_PASSES as the
    %d, and it printed 2 while the harness composed 9. A pass missing from the
    table produced no line at all here, so "ran and reported nothing" and "does
    not exist" were the same output -- which is the defect the whole block
    exists to prevent, arriving in the block itself.
    """
    p = lambda s="": out.append(s)

    chain = harness_pass_chain()
    exp = post_pass_expectations(chain)
    unmeasured = [e for e in exp if e["state"] == "unmeasured"]
    p("")
    p("  BATCH POST-PASSES: %d expected in a V_eta run%s, over %d corpus "
      "report(s)" % (len(exp), "" if chain["derived"] else
                     " (NOT DERIVED -- render-table floor)", len(reports)))
    p("      DENOMINATOR: %d measurable (they attach a report), %d UNMEASURED "
      "BY CONSTRUCTION" % (len(exp) - len(unmeasured), len(unmeasured)))
    for e in unmeasured:
        p("      *** did2.convert.%s RAN IN EVERY ONE OF THESE %d REPORT(S) AND"
          % (e["fn"], len(reports)))
        p("      *** ATTACHED NO REPORT STRUCT. Nothing below sums its work,")
        p("      *** and no total in this digest is evidence about it.")
    if not reports:
        p("      (no reports)")
        return

    def corpus_of(rep, i):
        return str(rep.get("corpus") or "report #%d" % (i + 1))

    for e in exp:
        if e["state"] in ("unmeasured", "unrendered", "not_in_chain"):
            if e["state"] == "unrendered":
                p("")
                p("    %s  (did2.convert.%s)" % (e["field"], e["fn"]))
                p("      NO ROWS IN THIS DIGEST'S RENDER TABLE -- the report")
                p("      carries this pass and nothing here reads it.")
            elif e["state"] == "not_in_chain":
                p("")
                p("    %s  (did2.convert.%s)" % (e["field"], e["fn"]))
                p("      *** NOT COMPOSED BY ANY REPORT-WRITING CALL SITE.")
                p("      *** Totals for it would be coverage of a pass that")
                p("      *** does not run; none are printed.")
            continue
        name, fn, rows = e["field"], "did2.convert.%s" % e["fn"], e["rows"]
        carried, missing, failed_in, noop_in = [], [], [], []
        totals = {}
        # PER-COUNTER presence, not just per-pass. A pass can be present in
        # every report while a COUNTER inside it is present in only some -- that
        # is what an older report looks like after a counter is added, and the
        # sum over the carriers then prints as a whole-corpus figure. Naming the
        # reports that contributed nothing is the same rule
        # rollup_legacy_ndi_document already applies one level up.
        key_missing_in = {}
        for i, r in enumerate(reports):
            rep = r.get(name)
            if not isinstance(rep, dict):
                missing.append(corpus_of(r, i))
                continue
            if rep.get("pass_failed"):
                failed_in.append(corpus_of(r, i))
                continue
            if rep.get("ran") is False:
                noop_in.append(corpus_of(r, i))
                continue
            carried.append(corpus_of(r, i))
            for key, _label in rows:
                if key in rep:
                    try:
                        totals[key] = totals.get(key, 0) + int(rep[key] or 0)
                    except (TypeError, ValueError):
                        pass
                else:
                    key_missing_in.setdefault(key, []).append(corpus_of(r, i))

        p("")
        p("    %s  (%s)" % (name, fn))
        p("      DENOMINATOR: ran in %d of %d report(s); %d absent, %d FAILED, "
          "%d no-op" % (len(carried), len(reports), len(missing),
                        len(failed_in), len(noop_in)))
        if failed_in:
            p("      *** FAILED in: %s" % ", ".join(failed_in))
            p("      *** those corpora's documents are in PASS-1 FORM for this")
            p("      *** pass; the totals below are sums over %d corpora only."
              % len(carried))
        if missing and carried:
            # MIXED presence: the trap. Healthy in every block it appears in,
            # invisible in the ones it does not.
            p("      *** NOT PRESENT in: %s" % ", ".join(missing))
            p("      *** a pass that ran on some corpora and not others is the")
            p("      *** trap this section exists to catch -- do not read the")
            p("      *** totals below as whole-corpus figures.")
        elif missing:
            # Absent EVERYWHERE. A different fact, and the one that means the
            # pass is not wired into the harness at all (or these reports
            # predate the wiring). Saying "some corpora and not others" here
            # would be false.
            p("      *** NOT PRESENT IN ANY REPORT: %s" % ", ".join(missing))
            p("      *** either the pass is not wired into the harness, or")
            p("      *** these reports predate the wiring. It measured nothing.")
        if noop_in:
            p("      no-op (non-V_eta target or empty batch) in: %s"
              % ", ".join(noop_in))
        if not carried:
            p("      (nothing to total)")
            continue
        partial = []
        for key, label in rows:
            if key in totals:
                absent_in = key_missing_in.get(key) or []
                mark = ""
                if absent_in:
                    mark = ("   <-- PARTIAL: summed over %d of %d report(s)"
                            % (len(carried) - len(absent_in), len(carried)))
                    partial.append((key, absent_in))
                p("          %10d  %s%s" % (totals[key], label, mark))
            else:
                p("          %10s  %s" % ("(absent)", label))
        # THE SITE OF THE ORIGINAL DEFECT. Run 31508009545 printed `8433 epochs
        # minted` and `8433 epoch documents to anchor to` HERE, in the rollup,
        # while the rollup's epoch-association block printed 0 a few lines
        # above. Both sides now name their batch.
        if name in ("epoch_mint", "valid_interval_decompose"):
            _render_post_pass_epoch_population(
                name, totals.get("documents_inspected"), p,
                scope=" (summed over %d report(s))" % len(carried))
        if partial:
            # NAMED, NOT TREATED AS ZEROS. A report that does not carry a
            # counter has not measured 0 of it; it has measured nothing. The
            # sum above is over the others, and this says which.
            p("      *** SOME COUNTERS ARE SUMMED OVER FEWER REPORTS THAN THE")
            p("      *** PASS RAN IN. A report with no such counter contributes")
            p("      *** NOTHING and is named here rather than counted as 0:")
            for key, absent_in in partial:
                p("      ***   %-32s no such counter in: %s"
                  % (key, ", ".join(absent_in)))
        if name == "openminds_citations":
            _rollup_openminds_citations_reading(totals, key_missing_in,
                                                carried, rows, reports, p)
        if name == "response_parameters_fold":
            _rollup_response_parameters_reading(totals, key_missing_in,
                                                carried, p)


def _rollup_denominator(totals, key_missing_in, carried, key, label, p,
                        when_absent, when_zero):
    """Cross-corpus denominator, in the SAME three states as the per-corpus one.

    THE MIDDLE STATE IS THE ONE THIS PROJECT KEEPS PAYING FOR. A rollup that
    reads 0 because no report carried the counter, and a rollup that reads 0
    because the counter really was 0 everywhere, print identically unless the
    first is named. A report contributing no counter has measured NOTHING; it
    has not measured zero, and it is NAMED here rather than summed in.

    Returns the total, or None when nothing carried it.
    """
    if key not in totals:
        absent_in = key_missing_in.get(key) or []
        p("      *** `%s` IS NOT CARRIED BY ANY OF THE %d REPORT(S) THAT RAN"
          % (key, len(carried)))
        p("      *** THE PASS%s."
          % (" (absent in: %s)" % ", ".join(absent_in) if absent_in else ""))
        for line in when_absent:
            p("      *** %s" % line)
        p("      *** That is UNMEASURED, and it is not the same as zero.")
        return None
    total = totals[key]
    absent_in = key_missing_in.get(key) or []
    p("      DENOMINATOR: %d %s across %d report(s)%s"
      % (total, label, len(carried) - len(absent_in),
         "; NOT CARRIED BY: %s" % ", ".join(absent_in) if absent_in else ""))
    if total == 0:
        for line in when_zero:
            p("      *** %s" % line)
    return total


def _rollup_openminds_citations_reading(totals, key_missing_in, carried, rows,
                                        reports, p):
    """The cross-corpus reading of the citation assembly."""
    p("      THE CITATION ASSEMBLY -- the reading of the totals above")
    seen = _rollup_denominator(
        totals, key_missing_in, carried, "openminds_documents_seen",
        "`openminds` document(s)", p,
        when_absent=["These counters landed 2026-08-11."],
        when_zero=[
            "No corpus in this run holds an openMINDS graph store, so every",
            "total above is VACUOUS -- 'the assembly could not fire', not",
            "'the assembly found nothing wrong'. The METADATA TIER rollup",
            "above is where the graph-vs-editor split is actually measured.",
        ])
    if not seen:
        return
    consumed = totals.get("components_consumed", 0)
    withheld = totals.get("components_withheld", 0)
    reverted = totals.get("components_reverted_on_validation", 0)
    p("      %8d  component(s) consumed, %d WITHHELD, %d REVERTED"
      % (consumed, withheld, reverted))
    if withheld or reverted:
        # NAMED PER CORPUS. A component withheld in one corpus and consumed in
        # five reads as healthy five times, which is the same trap the coverage
        # line above exists for, one level down.
        for field, label in (("components_withheld", "WITHHELD"),
                             ("components_reverted_on_validation", "REVERTED")):
            names = []
            for i, r in enumerate(reports):
                block = r.get("openminds_citations")
                if not isinstance(block, dict):
                    continue
                try:
                    if int(block.get(field) or 0) > 0:
                        names.append(str(r.get("corpus") or "report #%d" % (i + 1)))
                except (TypeError, ValueError):
                    pass
            if names:
                p("      *** %s in: %s" % (label, ", ".join(names)))
        p("      *** A withheld component leaves the corpus exactly as pass 1")
        p("      *** left it; a reverted one means a body this pass BUILT")
        p("      *** failed validation. The first is the orphan guard working,")
        p("      *** the second is a defect in the build.")
    if consumed == 0 and seen:
        p("      *** %d `openminds` document(s) seen and NOT ONE component" % seen)
        p("      *** consumed. Every one was either rootless, withheld or")
        p("      *** reverted -- the emitted totals below are all 0 for that")
        p("      *** reason and not because the graph was empty.")


def _rollup_response_parameters_reading(totals, key_missing_in, carried, p):
    """The cross-corpus reading of the #61 resolver."""
    p("      THE STIMULUS-RESPONSE FOLD -- the reading of the totals above")
    leaves = _rollup_denominator(
        totals, key_missing_in, carried, "leaves_seen",
        "harmonic_component calculation(s)", p,
        when_absent=["These counters landed 2026-08-11."],
        when_zero=[
            "No leaf reached the fold in any corpus, so every INLINE and",
            "REFUSAL total above is VACUOUS. Read `suppressed_responses_seen`",
            "next: it is measured independently and is NOT vacuous.",
        ])
    if leaves is None:
        return
    suppressed = totals.get("suppressed_responses_seen")
    if leaves == 0:
        if suppressed is None:
            p("      *** and `suppressed_responses_seen` is carried by no report,")
            p("      *** so the reading that would distinguish 'no responses'")
            p("      *** from 'pass 1 suppressed every fold' is UNMEASURED.")
        elif suppressed:
            p("      *** %d v1 response(s) STILL SUPPRESSED across the run. The"
              % suppressed)
            p("      *** fold is BLOCKED UPSTREAM by pass 1's epoch gate, which")
            p("      *** is the expected state until #60 lands. The zeros above")
            p("      *** describe that gate, not this pass.")
        else:
            p("      *** 0 leaves beside 0 suppressed responses: no corpus in")
            p("      *** this run holds stimulus responses at all.")
    seen = totals.get("parameters_documents_seen")
    unref = totals.get("parameters_documents_unreferenced_after")
    if seen is None:
        p("      *** the conversion denominator is carried by no report.")
        return
    p("      METHOD SHARING: %d parameters document(s) converted in place over %d report(s)"
      % (seen, len(carried)))
    if seen == 0:
        p("      *** 0 seen -- the sharing rows are VACUOUS in this run.")
    elif unref is not None:
        p("      %8d  method document(s) no response uses (kept: they are" % unref)
        p("                the methods; a reading about sharing, not a deletion")
        p("                gate).")


def digest(reports_dirs):
    """Return (lines, failed_paths). Never raises on a malformed report.

    reports_dirs is a root or a list of roots.
    """
    if isinstance(reports_dirs, str):
        reports_dirs = [reports_dirs]
    out, failed = [], []
    files, all_paths, dirs_walked = find_reports(reports_dirs)

    # RULE 5, the digest's own denominator, printed FIRST and unconditionally.
    # Run #3 printed "NO CORPUS REPORTS FOUND" and exited 0 while five
    # artifacts sat unread one directory deeper. "Found nothing" and "looked
    # in the wrong place" have to be distinguishable from the output alone.
    out.append("REPORT SEARCH: %d file(s) matching *-summary.json under %s "
               "(%d director(ies) walked, %d duplicate(s) collapsed)"
               % (len(all_paths), ", ".join(repr(d) for d in reports_dirs),
                  dirs_walked, len(all_paths) - len(files)))
    for path in files:
        out.append("  read: %s" % path)

    # RULE 5, second half of the leading denominator: how many batch post-passes
    # a V_eta run is expected to have executed, where that number was derived
    # from, and how many of them CANNOT be measured however many reports are
    # read. It prints BEFORE the reports are parsed and before any per-pass
    # detail, and it prints even when there are no reports at all -- a pass that
    # measures nothing is a fact about the pipeline, not about this input.
    #
    # AND IT IS A GATE, not a banner. `pass_census_gate` is evaluated ONCE, here
    # -- not at each of the three sites that RENDER the same derived fact -- so
    # one defect counts once however many corpora were read. See that function
    # for the four conditions, their separate severities, and the count measured
    # at 0 for each before it was armed.
    try:
        render_pass_census(out)
        failed.extend(pass_census_gate(out=out))
    except Exception:
        out.append("  *** BATCH POST-PASS CENSUS FAILED -- the expected set is")
        out.append("  *** UNKNOWN for this run, not empty:")
        out.append(traceback.format_exc())
        failed.append("<pass-census>")

    if not files:
        out.append("NO CORPUS REPORTS FOUND (no *-summary.json at any depth "
                   "under %s)" % ", ".join(reports_dirs))
        for d in reports_dirs:
            if not os.path.isdir(d):
                out.append("  the directory itself does not exist: %s" % d)
        # `failed +` RATHER THAN A BARE LIST. This return used to DISCARD
        # everything already in `failed`, so a pass-census finding was silently
        # dropped in exactly the runs that have no reports -- a gate disarmed by
        # the one input condition that guarantees nobody is looking at the rest
        # of the output. Both facts are true at once and both are reported.
        return (out, failed + [MISSING_REPORTS])

    out.append("=" * 72)
    out.append("CORPUS CENSUS DIGEST  (%d corpus report(s))" % len(files))
    out.append("=" * 72)

    parsed = []
    for path in files:
        try:
            with open(path) as fh:
                r = json.load(fh)
        except Exception as exc:
            out.append("")
            out.append("%s: UNREADABLE (%s)" % (path, exc))
            failed.append(path)
            continue
        parsed.append(r)
        try:
            render_report(r, out)
        except Exception:
            # Isolate per corpus: one malformed report must not suppress the
            # other five. Run #256 lost its two largest corpora to exactly this.
            out.append("  *** DIGEST FAILED for this corpus -- output above is partial:")
            out.append(traceback.format_exc())
            failed.append(path)

    # Isolated the same way, and for the same reason: a defect in the ROLLUP
    # must not destroy six corpora's per-corpus output. That is precisely how
    # run #256 lost its two largest reports.
    try:
        for _finding in rollup(parsed, out) or []:
            # One sentinel however many rows disagreed: `failed` is rendered as
            # a list of report paths and a finding is not a path. The rows
            # themselves are already printed, in full, above.
            if EPOCH_POPULATIONS_DISAGREE not in failed:
                failed.append(EPOCH_POPULATIONS_DISAGREE)
    except Exception:
        out.append("")
        out.append("  *** CROSS-CORPUS ROLLUP FAILED -- per-corpus output above stands:")
        out.append(traceback.format_exc())
        failed.append("<rollup>")
    try:
        if rollup_rig_file_patterns(parsed, out):
            failed.append(RIG_FILE_PATTERNS_DIFFER)
    except Exception:
        out.append("")
        out.append("  *** RIG FILE PATTERN ROLLUP FAILED:")
        out.append(traceback.format_exc())
        failed.append("<rig file pattern rollup>")

    out.append("")
    out.append("=" * 72)
    return out, failed


def main(argv):
    reports_dirs = argv[1:] or ["corpus-reports"]
    lines, failed = digest(reports_dirs)
    print("\n".join(lines))
    if failed:
        print("DIGEST FAILED on %d report(s): %s" % (len(failed), ", ".join(failed)))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
