function tf = rigsAreStated(cache)
%RIGSARESTATED True when the loaded schema retires the DAQ and clock configuration classes.
%
%   TF = did2.convert.rigsAreStated() is true when the schema in use retires
%   `acquisition_configuration` (its class_disposition_meta.json lists it,
%   did2.schema.retiredIndex). TF = did2.convert.rigsAreStated(CACHE) asks
%   the schema cache CACHE ([] = the shared one).
%
%   WHY. did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10
%   [DAQ setup is statements about the rig] and [clock alignment setup is
%   statements about the rigs]: `acquisition_configuration`,
%   `acquisition_reader`, `epoch_file_pattern`, `epoch_parameter_reader`,
%   `clock_alignment_configuration` and `clock_alignment_policy` retire; a
%   rig is its `device` entity with "epoch file format" assertions, and the
%   rigs' clocks are related by "temporally aligned with" (EMPTY:0000440)
%   relations. The six classes retire in one did-schema change, so one class
%   answers for all of them. ASKED OF THE SCHEMA, as
%   did2.convert.acquisitionConfigurationClass is: on a schema that still
%   holds the classes as persist (did-schema `main` today) it is false and
%   every writer writes the configuration documents as before (CLAUDE.md
%   section 3: the siblings change first, then the schema retires the old
%   shape).
%
%   When TF is true (Jess Haley, 2026-12-11, the same document):
%     - [rig v1 ids go to their assertions], [rig v1 ids by own file;
%       syncgraph rebuilt] (1): the v1 `daqsystem` id goes to the rig's
%       device entity; a `daqreader`'s to the recorded-data epoch file format
%       assertion; a `filenavigator`'s to its probe-map file's format
%       assertion; a `daqmetadatareader`'s to the format assertion of the file
%       it reads (did2.convert.rigPlan);
%     - [clock alignment edge names]: an ingestion manifest points at the
%       device by `acquisition_system_id`, a clock alignment at its device
%       relation by `device_alignment_id`;
%     - [rig clock alignment shape], [every device pair aligned]: a v1
%       syncrule becomes relations between the rig devices; a v1 syncgraph
%       keeps no id.
%
%   See also did2.convert.rigPlan, did2.convert.rigFileKinds,
%   did2.schema.retiredIndex.

if nargin < 1 || isempty(cache)
    ix = did2.schema.retiredIndex();   % the shared cache's, built once per cache
else
    ix = did2.schema.retiredIndex(cache.classDisposition);
end
tf = ix.present && isKey(ix.byName, 'acquisition_configuration');
end
