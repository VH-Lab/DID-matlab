function [names, rows] = noMigratorCarryRows(v1Name)
%NOMIGRATORCARRYROWS The v1 classes with no migrator, carried whole as v1, and each one's carry register row.
%
%   NAMES = did2.convert.noMigratorCarryRows() is a cellstr of v1 class names
%   (the v1 spelling, document_class.class_name exactly as v1 writes it).
%   did2.convert.v1_to_v2 carries a document of one of these classes whole as
%   v1: the untouched v1 source, stamped did_v1, with a `carried_as_v1` note
%   citing the class's row. No migrator runs on it.
%
%   [NAMES, ROWS] = did2.convert.noMigratorCarryRows() also returns each
%   class's carry register row as the tag a carry note cites ('[carry-158]';
%   did-schema schemas/registry/did_v2_carry_register.json). The tags are
%   written out below so tools/check_carry_citations.py finds them (the
%   v1_to_v2 carry site names this file with `via`).
%
%   ROW = did2.convert.noMigratorCarryRows(V1NAME) is the tag for V1NAME, or
%   '' when V1NAME is not listed.
%
%   WHY. Decided by Jess Haley, 2026-10-31 [classes without a migrator carry
%   as v1] (did-schema docs/plans/did_v2_go_forward_class_audit.md), "Ok" to:
%   "the 9 v1 classes with no migrator are kept unchanged as v1 [...] Each
%   would get a carry row, and a migrator can replace that row later." A class
%   that gets a migrator leaves this table, and its row leaves the register.
%
%   THE LIST is the 7 of those 9 that have no conversion anywhere. The other
%   two are NOT listed: they keep their conversions (Decided by Jess Haley,
%   2026-11-01 [ensemble and generic_file keep their conversions]; v1_to_v2
%   hands them on). `ensemble` is converted by NDI's second
%   pass (ndi.migrate.internal.ensembleMembership; did-schema
%   did_v2_ensemble_plan.md [ensemble retired]). `generic_file` is converted by
%   the batch pass did2.convert.foldGenericFiles.
%
%   AND the NDIcalc-vis-matlab bootstrap calculation added at ca03e33
%   (VH-Lab/NDIcalc-vis-matlab#109), speedtuning_bootstrap_calc: Decided by
%   Jess Haley, 2026-12-09 [bootstrap classes carried for now], "I think #503
%   being carried for now makes sense": carried whole as v1 and counted
%   (carry-204) until a V_eta target is decided (did-schema #503). Without a
%   row here v1_to_v2 quarantined it (no migrator). Then Decided by Jess
%   Haley, 2026-12-10 [bootstrap speed tuning waits for a dataset]: "neither
%   class gets a V_eta target now; both stay carried whole ... until a
%   dataset that holds them is imported". So carry-204 is awaiting_home: under
%   [corpora first] the document stays readable as v1 and the migration
%   report lists it by id, why 'waits for its v2 home' (the v1_to_v2 note is
%   '[carry-204] awaiting_home: ...').
%
%   AND the two NDI main templates added at 16989342 (VH-Lab/NDI-matlab#1370),
%   imageROI and imageFieldRegistration (written by
%   ndi.setup.conv.vhlab.twophoton.importStackROIs and importStackRegistration):
%   Decided by Jess Haley, 2026-12-15 [imageROI and imageFieldRegistration
%   carry as v1], "Yes to all three" (did-schema #548): each is carried whole
%   as v1 with its own awaiting_home row (carry-218, carry-219), as
%   animalsubject is (carry-158), instead of being quarantined; under
%   [corpora first] the migration report lists each by id, why 'waits for its
%   v2 home'. No corpus holds either.
%
%   AND the NDIcalc-vis-matlab template added at 33c0b86,
%   orientation_direction_tuning_bootstrap (a bootstrap of one element's
%   orientation / direction fit; read by vis.oridir.cellmap.bootstrapTable):
%   Decided by Jess Haley, 2026-12-31 [the oridir bootstrap is carried as v1]
%   (did-schema #564), "Ok": it "is handled like `speed_tuning_bootstrap`:
%   carried whole as v1 until a dataset holds it". Its own awaiting_home row
%   (carry-223), as speedtuning_bootstrap_calc has carry-204; without a row
%   here v1_to_v2 quarantined it (no migrator). No corpus holds one.
%
%   NOT LISTED since 2026-12-11: hartley_reverse_correlation,
%   reverse_correlation and speed_tuning_bootstrap, which this table carried
%   with rows of their own ([last rename-pass classes], [bootstrap classes
%   carried for now]). Each only ever appears as a section of another
%   document, so a standalone one is malformed (Decided by Jess Haley,
%   2026-12-11 [section-only classes fold in]; did2.convert.sectionOnlyClasses,
%   which v1_to_v2 checks before this table).
%
%   See also did2.convert.v1_to_v2, did2.convert.rawV1Classes.

arguments
    v1Name {mustBeTextScalar} = ''
end

table = { ...
    'animalsubject',            '[carry-158]'; ...
    'demoNDISeries',            '[carry-159]'; ...
    'demoNDISeriesMixed',       '[carry-160]'; ...
    'imageCollection',          '[carry-161]'; ...
    'projectvar',               '[carry-162]'; ...
    'stimulus_parameter_table', '[carry-163]'; ...
    'valid_interval',           '[carry-164]'; ...
    'speedtuning_bootstrap_calc', '[carry-204]'; ...
    'orientation_direction_tuning_bootstrap', '[carry-223]'; ...
    'imageROI',                 '[carry-218]'; ...
    'imageFieldRegistration',   '[carry-219]'};

if nargin > 0
    i = find(strcmp(table(:, 1), char(v1Name)), 1);
    if isempty(i)
        names = '';
    else
        names = table{i, 2};
    end
    return;
end
names = table(:, 1)';
rows = table(:, 2)';
end
