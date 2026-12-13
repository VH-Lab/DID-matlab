function tests = testMigratorsJDaqConfiguration
%TESTMIGRATORSJDAQCONFIGURATION The daq CONFIGURATION fold (#59), TargetVersion 'V_eta'.
%
%   Covers the three did_v1 configuration classes that had no migrator:
%
%     daqreader          -> `software`                    (dissolves, id preserved)
%     daqmetadatareader  -> `acquisition_metadata_reader` + `software`
%     daqsystem          -> `acquisition_system` + `software`   (LIVE 2026-08-12)
%
%   The fourth member of the family, `filenavigator` -> `epoch_file_pattern`,
%   already has a migrator and its own test file
%   (testMigratorsJFileNavSoftware.m); it is not duplicated here.
%
%   TEAM-SIGN-OFF [daq configuration]: jess@walthamdatascience.com / 2026-08-08
%     (did-schema schemas/V_eta_daq_family_decisions.md:471)
%     "daqreader DISSOLVES into a `software` entity (base.id preserved);
%      daqmetadatareader -> `acquisition_metadata_reader`; daqsystem ->
%      `acquisition_system` <- entity, base.id AND base.name preserved because
%      the name is the join key; the invented `file_extension` and
%      `metadata_names` are DELETED; `reader_string` is KEPT as the de-encoded
%      daqreader_ndr.ndr_reader_string."
%
%   ---------------------------------------------------------------------
%   THE FIXTURES ARE BUILT FROM THE WRITERS, NEVER FROM A DID-SIDE SCHEMA
%   ---------------------------------------------------------------------
%   Every body below carries exactly the keys the NDI writer sets, including the
%   ones that look like noise:
%
%     +ndi/+daq/reader.m:264-267
%        ndi.document('daqreader','daqreader.ndi_daqreader_class',class(obj),
%                     'base.id',obj.id(),'base.session_id',ndi.session.empty_id())
%     +ndi/+daq/metadatareader.m:193-197
%        ndi.document('daqmetadatareader',
%           'daqmetadatareader.ndi_daqmetadatareader_class',class(obj),
%           'daqmetadatareader.tab_separated_file_parameter',obj.tab_..._parameter,
%           'base.id',obj.id(),'base.session_id',ndi.session.empty_id())
%     +ndi/+daq/system.m:485-497
%        ndi.document('daqsystem','daqsystem.ndi_daqsystem_class',class(obj),
%                     'base.id',...,'base.name',...,'base.session_id',...)
%        + set_dependency_value('filenavigator_id'/'daqreader_id')
%        + add_dependency_value_n('daqmetadatareader_id') IN A LOOP
%
%   Two of those details are load-bearing and are asserted rather than tidied
%   away:
%
%     (a) base.session_id on a reader is ndi.session.empty_id(), the sentinel
%         '0000000000000000_0000000000000000' ("applies in any session",
%         +ndi/+session/empty_id.m) -- NOT an empty string. A fixture that used
%         '' would exercise a document base.session_id's mustBeNonEmpty rejects.
%     (b) a daqsystem carries the template's BARE, EMPTY `daqmetadatareader_id`
%         entry ALONGSIDE the numbered `_1`, `_2` entries the writer appends
%         (+ndi/document.m:119-120 builds '<name>_<n+1>'), so the family reader
%         has to skip an empty bare entry and re-index from 1.
%
%   ---------------------------------------------------------------------
%   THE daqsystem GUARD IS GONE (2026-08-12) AND TWO TESTS ARE INVERTED
%   ---------------------------------------------------------------------
%   `acquisition_system` declared NO fields, so the source's one field,
%   `ndi_daqsystem_class`, had nowhere to land -- and it is not dead weight: it
%   is the object-reconstruction key, read at
%   +ndi/+database/+fun/ndi_document2ndi_object.m:38-42 via a CONSTRUCTED field
%   name (`['ndi_' obj_parent_string '_class']`) that no literal grep finds, and
%   reached from +ndi/session.m:167-169 (daqsystem_load). So the migrator passed
%   every real document through, and half these tests drove the guard.
%
%   jess@walthamdatascience.com named the home on 2026-08-12: option A, a SECOND
%   software edge, `software_id`, so the class name folds to a `software` entity
%   like the other three in this family. (Prose, not a signature line; the
%   signature for this family is in did-schema
%   schemas/V_eta_daq_family_decisions.md.)
%
%   TWO TESTS WERE INVERTED IN PLACE, NOT DELETED, because the old ones asserted
%   a DELIBERATE non-conversion and one of them said in its own comment that
%   inversion -- not patching -- was the correct treatment:
%
%     testDaqsystemPassesThroughWhileTheClassNameHasNoHome
%         -> testDaqsystemClassNameNowFoldsToASoftwareEntity
%     testDaqsystemPassthroughValidatesUnderVEta
%         -> testDaqsystemClassNameFoldValidatesUnderVEta
%
%   A residual passthrough remains, and CI showed it does NOT do what this
%   paragraph claimed. It read: "a body with NO class name AND NO edges has
%   nothing to declare, so `daqsystem` stays in `_KEEP_INFRA` and its tombstone
%   still has to validate". The tombstone does not validate that body -- it
%   REQUIRES `filenavigator_id`, `daqreader_id` and the `ndi_daqsystem_class`
%   field non-empty, which are the same three absences that route a body to the
%   passthrough in the first place. The branch is therefore a quarantine path by
%   construction, unreachable for real data (NDI writes the class name on every
%   document), and pinned as such by
%   testTheResidualPassthroughIsAQuarantinePathByConstruction -- INVERTED
%   2026-10-29 to testTheResidualDaqsystemIsCarriedWholeAsV1: the branch now
%   carries the body whole as v1 ([one folder, final classes only]).
%
%   THAT CORRECTION IS WHY THE LINE BELOW MATTERS, and it stayed true for
%   exactly one commit: nothing here had been executed when it was written, and
%   the first execution refuted a claim in this header. `daqsystem` does stay in
%   `_KEEP_INFRA` -- that half is right, and unrelated to the passthrough.
%
%   NOT VERIFIED BY EXECUTION: there is no MATLAB in the authoring environment,
%   so none of these tests has been run.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJDaqConfiguration');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% the configuration shape: on a schema that keeps the configuration classes
% (did2.unittest.helpers.useConfigurationSchema; [DAQ setup is statements about
% the rig], [clock alignment setup is statements about the rigs], Jess Haley,
% 2026-12-10, retire them on the flat-switch schema, where testStatedRigs
% tests the stated shape)
did2.unittest.helpers.useConfigurationSchema(testCase);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== harness =============================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = runJValidated(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
end

function assumeVEtaSchemas(testCase)
%ASSUMEVETASCHEMAS Skip unless the schema cache resolves the V_eta targets.
%   installSchemaPath only checks that SOME folder of *.json exists, so a
%   checkout of an older schema set would satisfy it and then fail these tests for the
%   wrong reason.
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the V_eta daq-configuration validation tests');
try
    cache = did2.schema.cache.shared();
    cache.getClass(did2.convert.acquisitionConfigurationClass());
    % did-schema #88: `acquisition_metadata_reader` became
    % `epoch_parameter_reader` (#73 item 65), and `software` is an `entity`
    % of type software (one entity class).
    cache.getClass('epoch_parameter_reader');
    cache.getClass('entity');
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not resolve the V_eta daq-configuration ' ...
         'targets (' err.message ').']);
end
end

function names = classNames(out)
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = did2.unittest.helpers.classKey(out.migrated{k});
end
end

function c = rigClasses(c)
%RIGCLASSES The classes a converted daqsystem emits: C, and, where membership
%   is stated and the relation bound (did2.convert.writesParticipation), the rig device's
%   "participates in" relation to its session ([every rig states its
%   session], Jess Haley, 2026-12-11; testDaqsystemDeviceParticipatesInItsSession).
if did2.convert.writesParticipation()
    c{end+1} = 'directed_relation';
end
end

function doc = firstOfClass(out, className)
doc = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        doc = out.migrated{k};
        return;
    end
end
end

function v = depValue(doc, name)
%DEPVALUE Read a depends_on target tolerantly.
%   A body a migrator MINTS spells the target `value`; a body that has been
%   through did2.convert.universalRenames spells it `document_id`. A passthrough
%   assertion and a fold assertion therefore read different keys off the same
%   field name, and hard-coding either one makes half of them silently read ''.
v = '';
deps = doc.get('depends_on');
for k = 1:numel(deps)
    d = deps(k);
    if ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    for key = {'document_id', 'value', 'id'}
        f = key{1};
        if isfield(d, f) && ~isempty(d.(f))
            v = char(d.(f));
            return;
        end
    end
    return;
end
end

function tf = hasDependency(doc, name)
tf = false;
deps = doc.get('depends_on');
for k = 1:numel(deps)
    d = deps(k);
    if isfield(d, 'name') && strcmp(char(d.name), name)
        tf = true;
        return;
    end
end
end

function msg = reasonsOf(out)
if isempty(out.quarantine)
    msg = 'no quarantined documents';
    return;
end
msg = '';
for k = 1:numel(out.quarantine)
    msg = [msg sprintf('[%s] %s\n', out.quarantine(k).class_name, ...
        out.quarantine(k).reason)]; %#ok<AGROW>
end
end

% ===================== fixtures, built from the writers ====================

function id = emptySessionId()
%EMPTYSESSIONID ndi.session.empty_id(): "applies in any session".
%   +ndi/+session/empty_id.m replaces every character of a fresh unique id with
%   '0', keeping the '_'. Reader and metadata-reader documents carry THIS, not ''.
id = '0000000000000000_0000000000000000';
end

function v1 = daqreaderV1(implClass)
v1 = struct();
v1.document_class = struct('class_name', 'daqreader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'reader_id_1', 'session_id', emptySessionId(), ...
    'name', '', 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqreader = struct('ndi_daqreader_class', implClass);
end

function v1 = daqmetadatareaderV1(implClass, tsvParameter)
v1 = struct();
v1.document_class = struct('class_name', 'daqmetadatareader', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'mdreader_id_1', 'session_id', emptySessionId(), ...
    'name', '', 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqmetadatareader = struct( ...
    'ndi_daqmetadatareader_class', implClass, ...
    'tab_separated_file_parameter', tsvParameter);
end

function v1 = daqsystemV1(implClass, metadataIds)
%DAQSYSTEMV1 A daqsystem exactly as +ndi/+daq/system.m:485-497 writes one.
%   METADATAIDS is a cellstr of metadata-reader ids; the BARE, EMPTY
%   `daqmetadatareader_id` entry from the template is always present beside them,
%   because add_dependency_value_n appends '_1', '_2', ... rather than filling it.
if nargin < 2
    metadataIds = {};
end
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'system_id_1', 'session_id', 'session_id_1', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', implClass);

names  = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
values = {'nav_id_1',         'reader_id_1',  ''};
for k = 1:numel(metadataIds)
    names{end+1}  = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
    values{end+1} = metadataIds{k};                        %#ok<AGROW>
end
v1.depends_on = struct('name', names, 'id', values);
end

% ===================== daqreader -> software ===============================

function testDaqreaderDissolvesIntoSoftware(testCase)
% RENAMED IN EFFECT, NOT IN TITLE: the fold is now reader + software, matching
% its sibling testMetadataReaderFoldsToTheReaderPlusSoftware below. `daqreader`
% used to go straight to a `software` entity, which left `reader_string`
% homeless -- `software` declares name / version / local_identifier and nothing
% else. `acquisition_reader` (did-schema 69fa66d) is the missing sibling, and
% the daq family now folds one way for both readers.
out = runJ(daqreaderV1('ndi.daq.reader.mfdaq.intan'));
names = classNames(out);
verifyEqual(testCase, numel(names), 2);
verifyTrue(testCase, any(strcmp(names, 'acquisition_reader')));
verifyTrue(testCase, any(strcmp(names, 'software')));

reader = firstOfClass(out, 'acquisition_reader');
verifyEqual(testCase, depValue(reader, 'software_id'), ...
    did2.document.idOf(firstOfClass(out, 'software')));

sw = firstOfClass(out, 'software');
verifyEqual(testCase, sw.get('name'), 'ndi.daq.reader.mfdaq.intan');
verifyEqual(testCase, sw.get('local_identifier'), ...
    'ndi.daq.reader.mfdaq.intan');
% v1's daqreader template has NO version field, so nothing may be invented here.
% verifyEmpty + verifyClass, NOT verifyEqual(...,''): verifyEqual compares SIZE
% and MATLAB has more than one empty char. jSoftware declares `version` as
% `(1,:) char`, whose size spec coerces a 0x0 '' to 1x0, so this failed with
% "Actual 1x0 / Expected 0x0" -- a fact about an argument block, not about the
% migration. jSoftware now normalises the empty; this assertion no longer
% depends on which empty it is either way.
% #88: a version is a text_assertion about the software; none is minted here
verifyFalse(testCase, any(strcmp(classNames(out), 'assertion+text')));
end

function testDaqreaderPreservesItsBaseId(testCase)
% THE POINT OF THE FOLD. daqreader_id is a declared dependency on FOUR NDI
% templates (daqsystem + the three ingest classes); minting a fresh id here
% would dangle every one of them -- the 11,448-orphan failure.
out = runJ(daqreaderV1('ndi.daq.reader.mfdaq.intan'));
verifyEqual(testCase, did2.document.idOf(out.migrated{1}), 'reader_id_1');
end

function testDaqreaderCarriesTheEmptySessionSentinel(testCase)
% ndi.session.empty_id() is a real 33-character value, not ''. Carrying it
% verbatim is what satisfies base.session_id's mustBeNonEmpty; a migrator that
% "cleaned it up" to '' would emit a document that cannot validate.
out = runJ(daqreaderV1('ndi.daq.reader.mfdaq.intan'));
verifyEqual(testCase, did2.convert.sessionOf(out.migrated{1}), emptySessionId());
end

function testDaqreaderWithoutAClassNamePassesThrough(testCase)
% No identity -> no entity. jSoftware returns [] for an empty name precisely so
% a caller cannot mint a nameless `software`.
v1 = daqreaderV1('');
out = runJ(v1);
verifyEqual(testCase, classNames(out), {'daqreader'});
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testDaqreaderWithAReaderStringPassesThrough(testCase)
% INVERTED 2026-08-13, and the old assertion is worth keeping in view because
% it was RIGHT ABOUT THE CODE AND WRONG ABOUT THE MODEL. It read:
%
%     verifyEqual(testCase, classNames(out), {'daqreader'});
%
% and it passed, because daqreader.m guarded on a populated `reader_string`
% and passed the body through. The guard existed for a real reason -- there
% was nowhere to put the string -- but the effect was that exactly the
% documents carrying the field the signed decision KEEPS were the ones that
% never folded, and they came to rest as `daqreader`, a class that decision
% retires. Both PRED `daqreader_ndr` documents are this case.
%
% `acquisition_reader` gives the string a home, so the guard is gone and the
% fold is unconditional. The test name is kept so the history is greppable;
% what it asserts is now the opposite.
v1 = daqreaderV1('ndi.daq.reader.mfdaq.ndr');
v1.daqreader.reader_string = 'intan';
out = runJ(v1);
names = classNames(out);
verifyEqual(testCase, numel(names), 2);
verifyTrue(testCase, any(strcmp(names, 'acquisition_reader')));
reader = firstOfClass(out, 'acquisition_reader');
verifyEqual(testCase, reader.get('reader_string'), 'intan');
% The id still rides on the reader -- that is what keeps daqsystem.reader_id
% resolving, and it is asserted separately in testDaqreaderPreservesItsBaseId.
verifyEqual(testCase, did2.document.idOf(reader), 'reader_id_1');
end

function testDaqreaderWithAReaderStringButNoClassEmitsNoEmptyEdge(testCase)
% A BRANCH THAT DID NOT EXIST BEFORE 2026-08-13, so it gets its own test
% rather than riding on another. Removing the reader_string guard created a
% path where there IS something to say (the string) but NO software entity to
% say it about -- jSoftware returns [] for an empty name, by design.
%
% The reader must still be emitted, and its `software_id` edge must be ABSENT,
% not present-and-blank. That distinction is the invented-empty-edge pattern
% this repository has paid for six times, and #37 RequiredDependencies being
% armed does NOT catch it here because the edge is optional -- so nothing but
% this assertion stands between us and a seventh row.
v1 = daqreaderV1('');
v1.daqreader.reader_string = 'intan';
out = runJ(v1);
verifyEqual(testCase, classNames(out), {'acquisition_reader'});
reader = firstOfClass(out, 'acquisition_reader');
verifyEqual(testCase, reader.get('reader_string'), 'intan');
verifyEmpty(testCase, depValue(reader, 'software_id'), ...
    'software_id must be ABSENT when there is no software, never blank');
end

% ===================== daqmetadatareader -> the reader class ===============

function testMetadataReaderFoldsToTheReaderPlusSoftware(testCase)
out = runJ(daqmetadatareaderV1('ndi.daq.metadatareader', '.*\.tsv\>'));
names = classNames(out);
verifyEqual(testCase, numel(names), 2);
verifyTrue(testCase, any(strcmp(names, 'epoch_parameter_reader')));
verifyTrue(testCase, any(strcmp(names, 'software')));

reader = firstOfClass(out, 'epoch_parameter_reader');
verifyEqual(testCase, did2.document.idOf(reader), 'mdreader_id_1');
verifyEqual(testCase, ...
    reader.get(did2.unittest.helpers.renamedPath('epoch_parameter_reader', 'file_regex')), ...
    filePatternsExpected('.*\.tsv\>'));

sw = firstOfClass(out, 'software');
verifyEqual(testCase, sw.get('name'), 'ndi.daq.metadatareader');
verifyEqual(testCase, depValue(reader, 'software_id'), did2.document.idOf(sw));
end

function testMetadataReaderPreservesItsBaseId(testCase)
% acquisition_metadata_file.acquisition_metadata_reader_id is declared REQUIRED
% and is filled from the SOURCE document's daqmetadatareader_id
% (migrators_j/daqmetadatareader_epochdata_ingested.m:74,94). A minted id here
% would leave that required edge pointing at nothing.
out = runJ(daqmetadatareaderV1('ndi.daq.metadatareader', '.*\.tsv\>'));
verifyEqual(testCase, ...
    did2.document.idOf(firstOfClass(out, 'epoch_parameter_reader')), ...
    'mdreader_id_1');
end

function testMetadataReaderMintsNoDaqsystemEdge(testCase)
% AN INVERTED-HISTORY PIN. V_eta used to declare a REQUIRED `daqsystem_id` on
% this class -- a name no did_v1 document has -- and it was empty on 59 of 59
% documents, 100% of the class, one row of the invented-empty-edge census. It
% validated clean, because +did2/+validate/references.m:90 skips empty edges.
% NDI declares the edge the OTHER way (daqsystem -> daqmetadatareader_id) and
% the schema half removed the invented one. Nothing may put it back.
out = runJ(daqmetadatareaderV1('ndi.daq.metadatareader', '.*\.tsv\>'));
reader = firstOfClass(out, 'epoch_parameter_reader');
verifyFalse(testCase, hasDependency(reader, 'daqsystem_id'));
end

function testMetadataReaderWithoutAClassNameOmitsTheSoftwareEdge(testCase)
% A file parameter with no implementation class is a real, convertible document.
% software_id is OMITTED rather than written empty: an empty edge is skipped by
% the reference validator, so writing one would be invisible rather than absent.
out = runJ(daqmetadatareaderV1('', '.*\.tsv\>'));
verifyEqual(testCase, classNames(out), {'epoch_parameter_reader'});
reader = out.migrated{1};
verifyFalse(testCase, hasDependency(reader, 'software_id'));
verifyEqual(testCase, ...
    reader.get(did2.unittest.helpers.renamedPath('epoch_parameter_reader', 'file_regex')), ...
    filePatternsExpected('.*\.tsv\>'));
end

function testMetadataReaderWithoutAPatternOmitsTheField(testCase)
% The base ndi.daq.metadatareader defaults tab_separated_file_parameter to ''
% (+ndi/+daq/metadatareader.m:36-39 reads it back and may find nothing), so this
% is the common subclassed case, not a contrivance. A blank field is what
% did2.validate.silentLoss counts as vacuous, so it is omitted.
out = runJ(daqmetadatareaderV1('ndi.daq.metadatareader.NewStimStims', ''));
reader = firstOfClass(out, 'epoch_parameter_reader');
blk = did2.document.blockOf(reader, 'epoch_parameter_reader');   % #88 (#73 item 65): renamed
verifyFalse(testCase, isfield(blk, 'metadata_file_pattern'));
end

function testMetadataReaderWithNothingToDeclarePassesThrough(testCase)
out = runJ(daqmetadatareaderV1('', ''));
verifyEqual(testCase, classNames(out), {'daqmetadatareader'});
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testHollowReadersAndSystemsAreCarriedWithANote(testCase)
% [one folder, final classes only] (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once no
% v1 document passes through under it. The nothing-to-declare branches above
% (daqreader, daqmetadatareader, daqsystem) still hand the document back
% unchanged, but now as a carry: stamped did_v1, with a `carried_as_v1` note
% ([passthrough stays v1]), not a silent did_v2 passthrough.
v0 = daqsystemV1('', {});
v0.depends_on = struct('name', {}, 'id', {});
bodies = {daqreaderV1(''), daqmetadatareaderV1('', ''), v0};
for k = 1:numel(bodies)
    out = runJ(bodies{k});
    verifyEqual(testCase, numel(out.migrated), 1);
    label = char(out.migrated{1}.get('document_class.class_name'));
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
        'did_v1', [label ': carried']);
    verifyTrue(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        [label ': the carry is noted']);
    if isfield(out.summary.migration_notes, 'carried_as_v1')
        verifyTrue(testCase, contains(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
            'nothing to declare'), label);
    end
end
end

% ===================== daqsystem -> acquisition_system =====================

function testDaqsystemClassNameNowFoldsToASoftwareEntity(testCase)
% THE INVERSION, 2026-08-12. This test was
% `testDaqsystemPassesThroughWhileTheClassNameHasNoHome` and asserted the exact
% opposite: a populated ndi_daqsystem_class meant PASS THROUGH, because
% `acquisition_system` had no home for the object-reconstruction key
% (+ndi/+database/+fun/ndi_document2ndi_object.m:38-42, reached from
% +ndi/session.m:167-169).
%
% The old test's own comment demanded this treatment -- "WHEN THE TEAM NAMES A
% HOME, THIS TEST IS INVERTED, NOT PATCHED" -- so the assertion is REVERSED in
% place rather than deleted, and the history stays legible. The team named the
% home on 2026-08-12 (jess@walthamdatascience.com, option A: a second software
% edge, `software_id`).
%
% THIS IS THE SHAPE OF EVERY REAL DOCUMENT: +ndi/+daq/system.m:486 writes
% class(obj) into ndi_daqsystem_class on every daqsystem NDI creates, so this
% test -- not the empty-class-name one below -- is the corpus path.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}));
% + the rig's device entity, Jess Haley 2026-11-19 [acquisition system is a
% device entity] (testDaqsystemMintsTheRigsDevice)
verifyEqual(testCase, classNames(out), rigClasses({did2.convert.acquisitionConfigurationClass(), 'software', 'device'}));
verifyEqual(testCase, out.summary.unconverted_count, 0);

sys = firstOfClass(out, did2.convert.acquisitionConfigurationClass());
sw  = firstOfClass(out, 'software');

% The class name is carried as the software entity's identity, and the edge
% points at THAT document -- not at a string field, which acquisition_system
% still does not have ("fields": []).
verifyEqual(testCase, sw.get('name'), 'ndi.daq.system.mfdaq');
verifyEqual(testCase, sw.get('local_identifier'), 'ndi.daq.system.mfdaq');
verifyEqual(testCase, depValue(sys, 'software_id'), did2.document.idOf(sw));

% v1's daqsystem template has ONE field and it is the class name, so there is no
% version to invent. verifyEmpty + verifyClass rather than verifyEqual(...,''),
% for the reason spelled out in testDaqreaderDissolvesIntoSoftware.
% #88: a version is a text_assertion about the software; none is minted here
verifyFalse(testCase, any(strcmp(classNames(out), 'assertion+text')));
end

function testDaqsystemMintsTheRigsDevice(testCase)
% Decided by Jess Haley, 2026-11-19 (did-schema
% docs/plans/did_v2_standing_wiring_plan.md): [acquisition system is a device
% entity] -- the rig is an `entity` of type device and the acquisition_system
% is the configuration that points at it by `device_id`; [migration mints the
% device by name] -- named by the v1 rig name (`daqsystem` base.name) only;
% [one device per session]. [local identifier required only where looked up]
% (Jess Haley, 2026-11-19, did-schema did_v2_go_forward_class_audit.md): the
% device type requires `name`, and the rig's device writes `name` only, so
% its local_identifier is empty.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}));
sys = firstOfClass(out, did2.convert.acquisitionConfigurationClass());
dev = firstOfClass(out, 'device');
verifyNotEmpty(testCase, dev, 'the daqsystem mints no device entity');
verifyEqual(testCase, dev.get('name'), 'intan1');
ds = dev.toStruct();
verifyTrue(testCase, ~isfield(did2.document.blockOf(ds, 'entity'), 'local_identifier') || isempty(did2.document.blockOf(ds, 'entity').local_identifier), ...
    'the rig''s device writes name only, no local_identifier');
verifyEqual(testCase, depValue(sys, 'device_id'), did2.document.idOf(dev));
verifyEqual(testCase, did2.unittest.helpers.sessionRead(dev, did2.schema.cache.sessionIdOf(dev.toStruct())), 'session_id_1');
% a fresh id: neither the rig's own (kept by the acquisition_system) nor its software's
sw = firstOfClass(out, 'software');
verifyNotEqual(testCase, did2.document.idOf(dev), 'system_id_1');
verifyNotEqual(testCase, did2.document.idOf(dev), did2.document.idOf(sw));
% derived, not random ([migration reliability practices] (b)): two runs agree
again = firstOfClass(runJ(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'})), 'device');
verifyEqual(testCase, did2.document.idOf(again), did2.document.idOf(dev));
end

function testTwoSessionsRigsOfOneNameAreTwoDevices(testCase)
% [one device per session] (Jess Haley, 2026-11-19): v1 records no serial
% number, so two sessions' rigs of one name are not known to be one board
% (T18); each session's daqsystem mints its own device.
a = daqsystemV1('ndi.daq.system.mfdaq', {});
b = a;
b.base.id = 'system_id_2';
b.base.session_id = 'session_id_2';
out = runJ({a, b});
devs = {};
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), 'device')
        devs{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
verifyNumElements(testCase, devs, 2);
verifyNotEqual(testCase, did2.document.idOf(devs{1}), did2.document.idOf(devs{2}));
verifyEqual(testCase, sort(cellfun(@(d) char(did2.unittest.helpers.sessionRead(d, did2.schema.cache.sessionIdOf(d.toStruct()))), ...
    devs, 'UniformOutput', false)), {'session_id_1', 'session_id_2'});
end

function testDaqsystemDeviceParticipatesInItsSession(testCase)
% [every rig states its session] (Decided by Jess Haley, 2026-12-11, did-schema
% docs/plans/did_v2_go_forward_class_audit.md): where membership is stated,
% the rig's device has one "participates in" (RO:0000056) relation to the
% session of its v1 daqsystem's base.session_id; its id is derived from the
% device and the session, so two runs agree; the run's notes count it. On a
% schema that stores the session (did-schema main) nothing is written.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}));
dev = firstOfClass(out, 'device');
rels = firstOfClass(out, 'directed_relation');
if ~did2.convert.writesParticipation()
    verifyEmpty(testCase, rels, 'no participates_in relation where the session is stored');
    verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
        && isfield(out.summary.migration_notes, 'session_participation_stated'));
    return;
end
assertNotEmpty(testCase, rels, 'the rig device states no session');
rb = rels.toStruct();
verifyEqual(testCase, did2.document.blockOf(rb, 'directed_relation').relation.node, 'RO:0000056');
verifyEqual(testCase, depValue(rels, 'child_id'), char(did2.document.idOf(dev)));
verifyEqual(testCase, depValue(rels, 'parent_id'), 'session_id_1');
verifyEqual(testCase, out.summary.migration_notes.session_participation_stated.count, 1);
verifyFalse(testCase, isfield(out.summary.migration_notes, 'session_participation_missing'));
again = firstOfClass(runJ(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'})), 'directed_relation');
verifyEqual(testCase, did2.document.idOf(again.toStruct()), did2.document.idOf(rb), ...
    'the relation''s id is derived, not random');
% two sessions' rigs: one relation each, to its own session, distinct ids
a = daqsystemV1('ndi.daq.system.mfdaq', {});
b = a;
b.base.id = 'system_id_2';
b.base.session_id = 'session_id_2';
two = runJ({a, b});
parents = {};
ids = {};
for k = 1:numel(two.migrated)
    if strcmp(did2.unittest.helpers.classKey(two.migrated{k}), 'directed_relation')
        parents{end+1} = depValue(two.migrated{k}, 'parent_id'); %#ok<AGROW>
        ids{end+1} = char(did2.document.idOf(two.migrated{k}.toStruct())); %#ok<AGROW>
    end
end
verifyEqual(testCase, sort(parents), {'session_id_1', 'session_id_2'});
verifyNotEqual(testCase, ids{1}, ids{2});
end

% Decided by Jess Haley, 2026-12-11 (did-schema did_v2_go_forward_class_audit.md):
% [rig output file format assertions], [epoch file format variable], [terms
% owed by today's decisions] (1): the rig device has one assertion per kind
% of file its epochs hold, variable "epoch file format", term the format, and
% one condition, variable "Regular expression" (EDAM:data_1352), holding the
% translated file pattern ([file patterns are I-Regexp], [epochs are equal
% stems]). The navigator and reader are read from the batch
% (did2.convert.rigFileKinds).
function testDaqsystemStatesItsEpochFileFormats(testCase)
assumeVEtaSchemas(testCase);
nav = struct('document_class', struct('class_name', 'filenavigator'), ...
    'base', struct('id', 'nav_id_1', 'session_id', 'session_id_1', 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'filenavigator', struct('ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
        'fileparameters', '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
        'epochprobemap_class', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', ...
        'epochprobemap_fileparameters', '{ ''vhintan_channelgrouping.txt'' }'));
rdr = struct('document_class', struct('class_name', 'daqreader'), ...
    'base', struct('id', 'reader_id_1', 'session_id', 'session_id_1', 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.intan'));
out = runJ({nav, rdr, daqsystemV1('ndi.daq.system.mfdaq', {})});
dev = firstOfClass(out, 'device');
assertNotEmpty(testCase, dev);
devId = char(did2.document.idOf(dev));
texts = {};
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), 'assertion+term') ...
            && strcmp(depValue(out.migrated{k}, 'entity_id'), devId)
        texts{end+1} = jsonencode(out.migrated{k}.toStruct()); %#ok<AGROW>
    end
end
verifyNumElements(testCase, texts, 4, 'one assertion per file kind');
expect = {
    'VH-Lab reference list format',     '([^/]+)/reference\\.txt'
    'Intan RHD format',                 '([^/]+)/[^/]*\\.rhd'
    'VH-Lab channel grouping format',   '([^/]+)/vhintan_channelgrouping\\.txt'
    'linear clock mapping text format', '([^/]+)/vhintan_intan2spike2time\\.txt'};
for e = 1:size(expect, 1)
    hit = texts(contains(texts, ['"' expect{e, 1} '"']));
    verifyNumElements(testCase, hit, 1, expect{e, 1});
    if isscalar(hit)
        verifyTrue(testCase, contains(hit{1}, '"epoch file format"'), expect{e, 1});
        verifyTrue(testCase, contains(hit{1}, '"Regular expression"'), expect{e, 1});
        verifyTrue(testCase, contains(hit{1}, ['"' expect{e, 2} '"']), expect{e, 1});
    end
end
% without its navigator in the batch the rig states no file format
alone = runJ(daqsystemV1('ndi.daq.system.mfdaq', {}));
for k = 1:numel(alone.migrated)
    verifyFalse(testCase, contains(jsonencode(alone.migrated{k}.toStruct()), '"epoch file format"'));
end
end

% Decided by Jess Haley, 2026-12-11 (did-schema did_v2_go_forward_class_audit.md):
% [PRED rigs settled] (1)-(3) and [stimulus marker signal terms]: PRED's
% stimulus rig (v1 reader rayolab_intanseries, through NDR 'intan') states its
% Intan RHD files and its NDI epoch probe map file, and one assertion, variable
% "stimulus marker signal" (EMPTY:0000586), value "active-low pulse"
% (EMPTY:0000587), with one condition, digital input channel (EMPTY:0000372),
% count 1. A rig read by any other reader states no marker.
function testPredStimulusRigStatesItsStimulusMarkerSignal(testCase)
assumeVEtaSchemas(testCase);
nav = struct('document_class', struct('class_name', 'filenavigator'), ...
    'base', struct('id', 'nav_id_1', 'session_id', 'session_id_1', 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'filenavigator', struct('ndi_filenavigator_class', 'ndi.file.navigator.rhd_series', ...
        'fileparameters', '{ ''#_\d{6}_\d{6}\.rhd\>'', ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }', ...
        'epochprobemap_class', 'ndi.epoch.epochprobemap_daqsystem', ...
        'epochprobemap_fileparameters', '{ ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }'));
rdr = struct('document_class', struct('class_name', 'daqreader_ndr'), ...
    'base', struct('id', 'reader_id_1', 'session_id', 'session_id_1', 'name', '', ...
        'datestamp', '2024-05-01T00:00:00.000Z'), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries'), ...
    'daqreader_ndr', struct('ndr_reader_string', 'intan', ...
        'ndi_daqreader_ndr_class', 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries'));
out = runJ({nav, rdr, daqsystemV1('ndi.daq.system.mfdaq', {})});
dev = firstOfClass(out, 'device');
assertNotEmpty(testCase, dev);
devId = char(did2.document.idOf(dev));
texts = {};
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), 'assertion+term') ...
            && strcmp(depValue(out.migrated{k}, 'entity_id'), devId)
        texts{end+1} = jsonencode(out.migrated{k}.toStruct()); %#ok<AGROW>
    end
end
verifyNumElements(testCase, texts, 3, 'two file kinds and the stimulus marker');
verifyNumElements(testCase, texts(contains(texts, '"Intan RHD format"')), 1);
verifyNumElements(testCase, texts(contains(texts, '"NDI epoch probe map format"')), 1);
marker = texts(contains(texts, '"stimulus marker signal"'));
verifyNumElements(testCase, marker, 1);
if isscalar(marker)
    verifyTrue(testCase, contains(marker{1}, '"EMPTY:0000586"'));
    verifyTrue(testCase, contains(marker{1}, '"active-low pulse"'));
    verifyTrue(testCase, contains(marker{1}, '"EMPTY:0000587"'));
    verifyTrue(testCase, contains(marker{1}, '"digital input channel"'));
    verifyTrue(testCase, contains(marker{1}, '"count":1'));
end
% the same rig read by NDR's plain reader states no marker
rdr.daqreader.ndi_daqreader_class = 'ndi.daq.reader.mfdaq.ndr';
rdr.daqreader_ndr.ndi_daqreader_ndr_class = 'ndi.daq.reader.mfdaq.ndr';
plain = runJ({nav, rdr, daqsystemV1('ndi.daq.system.mfdaq', {})});
for k = 1:numel(plain.migrated)
    verifyFalse(testCase, contains(jsonencode(plain.migrated{k}.toStruct()), '"stimulus marker signal"'));
end
end

function testAnUnnamedRigIsCarriedAsV1AndReportedMalformed(testCase)
% Decided by Jess Haley, 2026-11-26 [unnamed rig is malformed] (did-schema
% docs/plans/did_v2_standing_wiring_plan.md): "a v1 rig with no name is
% malformed source data: its documents are carried unchanged as v1 and the
% migration report names it as malformed [...]; no device is minted with a
% made-up name." Both shapes of "no name": base.name empty, and base.name
% absent. Each is carried byte for byte, no configuration, software or device
% is written, the note and the run's migration report name the rig and the
% reason, and summary.unnamed_rigs counts it against its denominator.
named = daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'});
empty = named;
empty.base.name = '';
absent = named;
absent.base = rmfield(absent.base, 'name');
cases = {empty, absent};
labels = {'empty base.name', 'absent base.name'};
for c = 1:numel(cases)
    out = runJ(cases{c});
    label = labels{c};
    verifyEqual(testCase, out.summary.quarantine_count, 0, label);
    verifyEqual(testCase, numel(out.migrated), 1, [label ': only the v1 source']);
    doc = out.migrated{1};
    verifyEqual(testCase, char(doc.get('document_class.class_name')), 'daqsystem', label);
    verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1', ...
        [label ': carried, not converted']);
    verifyEqual(testCase, char(did2.document.idOf(doc)), 'system_id_1', label);
    % unchanged: the carried body is the v1 source (its depends_on included)
    got = doc.toStruct();
    want = cases{c};
    verifyEqual(testCase, jsonencode(got.depends_on), jsonencode(want.depends_on), ...
        [label ': edges unchanged']);
    verifyEqual(testCase, jsonencode(got.daqsystem), jsonencode(want.daqsystem), ...
        [label ': block unchanged']);
    verifyEqual(testCase, jsonencode(got.base), jsonencode(want.base), ...
        [label ': base unchanged']);
    names = classNames(out);
    verifyFalse(testCase, any(strcmp(names, 'device')), [label ': no device minted']);
    verifyFalse(testCase, any(strcmp(names, 'software')), [label ': nothing minted']);
    verifyFalse(testCase, any(strcmp(names, did2.convert.acquisitionConfigurationClass())), label);
    % the note: malformed, naming the rig and the reason
    notes = out.summary.migration_notes;
    verifyTrue(testCase, isfield(notes, 'carried_as_v1'), [label ': the carry is noted']);
    if isfield(notes, 'carried_as_v1')
        d = notes.carried_as_v1.distinct_details{1};
        % [malformed cases cite carry-120] (Jess Haley, 2026-11-26)
        verifyTrue(testCase, startsWith(d, '[carry-120] malformed: rig system_id_1 has no name'), d);
        verifyTrue(testCase, contains(d, '[unnamed rig is malformed]'), d);
    end
    % the run's migration report lists it under carried_as_v1 with that reason
    rep = out.migration_report;
    verifyTrue(testCase, isfield(rep, 'carried_as_v1') && ~isempty(rep.carried_as_v1), ...
        [label ': the migration report lists the carry']);
    if isfield(rep, 'carried_as_v1') && ~isempty(rep.carried_as_v1)
        ca = rep.carried_as_v1;
        hit = strcmp({ca.document_id}, 'system_id_1');
        verifyEqual(testCase, nnz(hit), 1, [label ': one entry for the rig']);
        if nnz(hit) == 1
            verifyTrue(testCase, contains(ca(hit).reason, 'malformed: rig system_id_1 has no name'), ...
                ca(hit).reason);
        end
    end
    % the counter, with its denominator
    R = out.summary.unnamed_rigs;
    verifyEqual(testCase, R.daqsystems_inspected, 1, label);
    verifyEqual(testCase, R.converted, 0, label);
    verifyEqual(testCase, R.carried_as_v1, 1, label);
    verifyEqual(testCase, R.quarantined, 0, label);
    verifyEqual(testCase, R.unnamed_carried_malformed, 1, label);
    verifyNumElements(testCase, R.malformed, 1, label);
    if numel(R.malformed) == 1
        verifyTrue(testCase, startsWith(R.malformed{1}, 'rig system_id_1: no name'), R.malformed{1});
    end
end
end

function testANamedRigStillConvertsBesideAnUnnamedOne(testCase)
% The control for [unnamed rig is malformed]: in one batch, the named rig
% converts as before (configuration, software, device, with `device_id`), the
% unnamed one is carried, and the counter partitions its denominator.
named = daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'});
unnamed = named;
unnamed.base.id = 'system_id_2';
unnamed.base.name = '';
out = runJ({named, unnamed});
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
sys = firstOfClass(out, did2.convert.acquisitionConfigurationClass());
dev = firstOfClass(out, 'device');
verifyNotEmpty(testCase, sys, 'the named rig converts');
verifyNotEmpty(testCase, dev, 'the named rig mints its device');
if ~isempty(sys) && ~isempty(dev)
    verifyEqual(testCase, char(did2.document.idOf(sys)), 'system_id_1');
    verifyEqual(testCase, depValue(sys, 'device_id'), did2.document.idOf(dev));
    verifyEqual(testCase, dev.get('name'), 'intan1');
end
verifyEqual(testCase, nnz(strcmp(classNames(out), 'device')), 1, 'one device: the named rig''s');
carriedIds = {};
for k = 1:numel(out.migrated)
    if strcmp(char(out.migrated{k}.get('document_class.schema_version')), 'did_v1')
        carriedIds{end+1} = char(did2.document.idOf(out.migrated{k})); %#ok<AGROW>
    end
end
verifyEqual(testCase, carriedIds, {'system_id_2'}, 'only the unnamed rig is carried');
R = out.summary.unnamed_rigs;
verifyEqual(testCase, R.daqsystems_inspected, 2);
verifyEqual(testCase, R.converted, 1);
verifyEqual(testCase, R.carried_as_v1, 1);
verifyEqual(testCase, R.quarantined, 0);
verifyEqual(testCase, R.unnamed_carried_malformed, 1);
verifyEqual(testCase, R.converted + R.carried_as_v1 + R.quarantined, R.daqsystems_inspected);

% a batch of named rigs only: 0 malformed, out of a non-zero denominator
out = runJ(named);
R = out.summary.unnamed_rigs;
verifyEqual(testCase, R.daqsystems_inspected, 1);
verifyEqual(testCase, R.converted, 1);
verifyEqual(testCase, R.unnamed_carried_malformed, 0);
verifyEmpty(testCase, R.malformed);
end

function testAnUnnamedRigIsCarriedUnderValidation(testCase)
% With validation on (#37 RequiredDependencies armed, `device_id` required by
% did-schema #376), an unnamed rig quarantines nothing: it is carried as v1,
% and the reader and file navigator it points at still convert, keeping their
% ids, so the carried rig's edges still resolve.
assumeVEtaSchemas(testCase);
rig = daqsystemV1('ndi.daq.system.mfdaq', {});
rig.base.name = '';
out = runJValidated({daqreaderV1('ndi.daq.reader.mfdaq.intan'), rig});
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, out.summary.unnamed_rigs.unnamed_carried_malformed, 1);
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(ids, 'reader_id_1')), 'the reader converts, keeping its id');
verifyTrue(testCase, any(strcmp(ids, 'system_id_1')), 'the rig is carried, keeping its id');
end

function testDaqsystemSoftwareIdIsDistinctFromReaderId(testCase)
% THE WHOLE POINT OF THE SECOND EDGE. Both point at `software`, and they must
% name DIFFERENT documents: `software_id` is the rig's OWN implementation class,
% `reader_id` is the daqreader's preserved base.id -- a different component
% entirely. A fold that collapsed them would silently claim the rig and its
% reader are the same software.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq', {}));
sys = firstOfClass(out, did2.convert.acquisitionConfigurationClass());
verifyEqual(testCase, depValue(sys, 'reader_id'), 'reader_id_1');
verifyNotEqual(testCase, depValue(sys, 'software_id'), 'reader_id_1');
verifyNotEqual(testCase, depValue(sys, 'software_id'), '');
end

function testDaqsystemSoftwareTakesAFreshIdNotTheSystemsOwn(testCase)
% THE DIFFERENCE FROM daqreader.m, asserted so it cannot drift. daqreader
% DISSOLVES, so its base.id MOVES to the software document or four templates'
% `daqreader_id` edges dangle. A daqsystem does NOT dissolve -- its base.id stays
% on the acquisition_system, which is also where base.name (THE JOIN KEY) lives
% -- so the software entity gets a fresh id, as in filenavigator.m and
% daqmetadatareader.m. Overwriting it here would give two documents one id.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq', {}));
sys = firstOfClass(out, did2.convert.acquisitionConfigurationClass());
sw  = firstOfClass(out, 'software');
verifyEqual(testCase, did2.document.idOf(sys), 'system_id_1');
verifyNotEqual(testCase, did2.document.idOf(sw), 'system_id_1');
end

function testDaqsystemWithAClassNameAndNoEdgesIsRefused(testCase)
% INVERTED 2026-10-22 (was testDaqsystemWithAClassNameAndNoEdgesStillConverts):
% acquisition_system.reader_id and epoch_file_pattern_id are REQUIRED (Jess
% Haley 2026-10-22 [required acquisition edges]: ndi.daq.system cannot be
% built without them; the v1 daqsystem template requires filenavigator_id and
% daqreader_id too). A daqsystem with a class name and no edges no longer
% becomes an acquisition_system: it is quarantined, naming the edge.
v1 = daqsystemV1('ndi.daq.system.image', {});
v1.depends_on = struct('name', {}, 'id', {});
out = runJ(v1);
verifyFalse(testCase, any(cellfun(@did2.convert.isAcquisitionConfiguration, classNames(out))));
verifyEqual(testCase, numel(out.quarantine), 1);
verifySubstring(testCase, out.quarantine(1).reason, '_id');
end

function testDaqsystemFoldsTheThreeEdges(testCase)
% The three v1 edges, driven through a body with no ndi_daqsystem_class so that
% ONLY the edge mapping is under test. This body is no longer "the one shape the
% guard lets past" -- there is no guard -- but it is still worth keeping
% separate: it is the one shape that emits an acquisition_system with NO
% software beside it, which is what makes software_id's optionality real rather
% than theoretical.
out = runJ(daqsystemV1('', {'md_id_1', 'md_id_2'}));
verifyEqual(testCase, classNames(out), rigClasses({did2.convert.acquisitionConfigurationClass(), 'device'}));
sys = out.migrated{1};
verifyFalse(testCase, hasDependency(sys, 'software_id'));
verifyEqual(testCase, depValue(sys, 'reader_id'), 'reader_id_1');
verifyEqual(testCase, depValue(sys, 'epoch_file_pattern_id'), 'nav_id_1');
% #88: the metadata readers are the repeated epoch_parameter_reader_id edge
verifyEqual(testCase, depValues(sys, 'epoch_parameter_reader_id'), {'md_id_1', 'md_id_2'});
end

function testDaqsystemPreservesIdAndName(testCase)
% base.name is THE JOIN KEY: strcmpi'd in +ndi/+daq/system.m:229 (getprobes,
% probe -> device attribution), named in every syncrule's daqsystem1_name /
% daqsystem2_name, and queried as base.name by +ndi/session.m:148-160
% (daqsystem_load). A depends_on sweep sees none of that.
out = runJ(daqsystemV1('', {}));
sys = out.migrated{1};
verifyEqual(testCase, did2.document.idOf(sys), 'system_id_1');
% #88: V_eta writes no base.name; the system's name is acquisition_system.name
verifyEqual(testCase, sys.get([did2.convert.acquisitionConfigurationClass() '.name']), 'intan1');
end

function testDaqsystemSkipsTheEmptyBareFamilyEntry(testCase)
% The template ships a BARE `daqmetadatareader_id` with an empty value and the
% writer appends '_1', '_2' beside it rather than filling it
% (+ndi/document.m:119-120). Emitting an acquisition_metadata_reader_# for the
% empty bare entry would create an empty edge -- invisible to the validator,
% which skips them -- and shift the numbering of the real ones.
out = runJ(daqsystemV1('', {'md_id_1'}));
sys = out.migrated{1};
verifyEqual(testCase, depValues(sys, 'epoch_parameter_reader_id'), {'md_id_1'});
end

function testDaqsystemWithNoMetadataReadersEmitsNoFamily(testCase)
% A daqsystem with no metadata reader never enters the writer's loop, which is
% why NDI marks the edge "mustbenotempty": 0 and V_eta gives
% acquisition_metadata_reader_# min_count 0. The family is ABSENT, not empty.
out = runJ(daqsystemV1('', {}));
sys = out.migrated{1};
verifyFalse(testCase, hasDependency(sys, 'epoch_parameter_reader_id'));
verifyFalse(testCase, hasDependency(sys, 'daqmetadatareader_id'));
end

function testDaqsystemOmitsAnEdgeItCannotFill(testCase)
% UPDATED 2026-10-22: reader_id is REQUIRED ([required acquisition edges]), so
% a daqsystem with no daqreader is not written with the edge left out; it is
% quarantined, naming reader_id, rather than emitted half-built.
v1 = daqsystemV1('', {});
v1.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
                       'id',   {'nav_id_1',         ''});
out = runJ(v1);
verifyFalse(testCase, any(cellfun(@did2.convert.isAcquisitionConfiguration, classNames(out))));
verifyEqual(testCase, numel(out.quarantine), 1);
verifySubstring(testCase, out.quarantine(1).reason, 'reader_id');
end

function testDaqsystemWithNoEdgesAtAllPassesThrough(testCase)
v1 = daqsystemV1('', {});
v1.depends_on = struct('name', {}, 'id', {});
out = runJ(v1);
verifyEqual(testCase, classNames(out), {'daqsystem'});
end

% ===================== under the real V_eta validator ======================

function testDaqreaderFoldValidatesUnderVEta(testCase)
assumeVEtaSchemas(testCase);
out = runJValidated(daqreaderV1('ndi.daq.reader.mfdaq.intan'));
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
% Two bodies now, as for the metadata reader below. This is the assertion that
% would catch a REQUIRED `software_id` on `acquisition_reader`: #37
% RequiredDependencies is armed, so had that edge been declared required, a
% reader with no class name would quarantine here. It is declared OPTIONAL,
% matching its sibling.
verifyEqual(testCase, numel(out.migrated), 2);
end

function testMetadataReaderFoldValidatesUnderVEta(testCase)
assumeVEtaSchemas(testCase);
out = runJValidated(daqmetadatareaderV1('ndi.daq.metadatareader', '.*\.tsv\>'));
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, numel(out.migrated), 2);
end

function testDaqsystemFoldValidatesUnderVEta(testCase)
assumeVEtaSchemas(testCase);
out = runJValidated(daqsystemV1('', {'md_id_1', 'md_id_2'}));
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, classNames(out), rigClasses({did2.convert.acquisitionConfigurationClass(), 'device'}));
end

function testDaqsystemClassNameFoldValidatesUnderVEta(testCase)
% THE CORPUS PATH UNDER THE REAL VALIDATOR, and it is the assertion that would
% have caught a REQUIRED `software_id`. #37 RequiredDependencies is ARMED by
% default (+did2/+schema/cache.m:967-968), so had the new edge been declared
% required, every daqsystem whose class name is absent would quarantine here.
% It is declared OPTIONAL, and this test plus testDaqsystemFoldsTheThreeEdges
% (which emits NO software at all) cover both sides of that choice.
%
% This test was `testDaqsystemPassthroughValidatesUnderVEta` and asserted that
% the same body survived validation AS A daqsystem. The passthrough it protected
% is gone; what it was really guarding -- that this body reaches the validator
% cleanly -- is kept, now against the folded shape.
assumeVEtaSchemas(testCase);
out = runJValidated(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}));
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, classNames(out), rigClasses({did2.convert.acquisitionConfigurationClass(), 'software', 'device'}));
end

function testTheResidualDaqsystemIsCarriedWholeAsV1(testCase)
% INVERTED 2026-10-29 from testTheResidualPassthroughIsAQuarantinePathByConstruction,
% which pinned the all-empty daqsystem as a quarantine (1 quarantined, nothing
% surviving). Decided by Jess Haley, 2026-10-29 [one folder, final classes
% only] (did-schema V_eta_go_forward_class_audit.md): a retire class's v2 file
% is deleted once no v1 document passes through under it, so the residual
% branch no longer passes the body through to be validated against the
% `daqsystem` tombstone: it carries it whole as v1 with a `carried_as_v1`
% note ([passthrough stays v1], [generic stage is lossless]). A carried
% document is v1 and is not read against v2, so nothing is quarantined and the
% body survives untouched. That answers the open question the history below
% leaves to the team ("Either it should go, or it should refuse loudly").
%
% THE EARLIER HISTORY, kept: INVERTED 2026-08-12, ON ITS FIRST EXECUTION. It was
% `testDaqsystemTombstoneStillExistsForTheEmptyBody` and asserted
% quarantine_count 0 with the body surviving as `daqsystem`. CI says 1 and
% nothing survives, and CI is right -- the assertion was written from intent
% while the schema says the opposite.
%
% THE CONTRADICTION, and it is exact. `migrators_j/daqsystem.m:251` takes the
% residual passthrough only when implClass AND navId AND readerId AND mdIds are
% ALL empty. The `daqsystem` tombstone requires three of those same things:
%
%     filenavigator_id       mustBeNonEmpty TRUE
%     daqreader_id           mustBeNonEmpty TRUE
%     ndi_daqsystem_class    mustBeNonEmpty TRUE   (a field)
%
% So THE ONLY BODY THAT REACHES THE PASSTHROUGH IS THE ONE THE TOMBSTONE CANNOT
% VALIDATE. With #37 RequiredDependencies and #38 NonVacuousFields both ARMED,
% that is a quarantine, not a rescue. The migrator's comment at :253 -- "the
% source at least still carries its base identity" -- describes a preservation
% that does not happen, and is corrected there.
%
% WHY THIS IS NOT A REGRESSION TO FIX BY RELAXING THE SCHEMA. Those three
% constraints are the tombstone restated from the NDI writer, which sets
% `ndi_daqsystem_class` on every document it creates and gives every real rig a
% filenavigator and a daqreader. An all-empty `daqsystem` is not a document NDI
% can produce; it is a hollow one, and #38 exists to catch exactly that. Loosening
% the tombstone to admit it would trade a real guard for an unreachable case.
%
% WHAT IS LEFT OPEN, and it belongs to the team rather than to this test: the
% residual branch is now DEAD FOR REAL DATA and a TRAP if it ever fires. Either
% it should go, or it should refuse loudly instead of emitting a body that
% quarantines downstream. This test pins the behaviour as it is so the choice is
% made deliberately and not discovered in a corpus run.
assumeVEtaSchemas(testCase);
v1 = daqsystemV1('', {});
v1.depends_on = struct('name', {}, 'id', {});
out = runJValidated(v1);
verifyEqual(testCase, out.summary.quarantine_count, 0, ...
    'an all-empty daqsystem is carried whole as v1, never quarantined');
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
    'did_v1', 'carried, not passed through as a v2 document');
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), 'daqsystem');
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
if isfield(notes, 'carried_as_v1')
    verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, ...
        'nothing to declare'), notes.carried_as_v1.distinct_details{1});
end
end

function testTheFoldsLeaveNoEmptyRequiredEdgeAndNoFragment(testCase)
% quarantine_count alone proves nothing here: every edge this family emits is
% OPTIONAL, and +did2/+validate/references.m:90 skips empty edges, so a hollow
% document would pass validation silently. These are the instruments that see it.
assumeVEtaSchemas(testCase);
out = runJValidated(daqmetadatareaderV1('ndi.daq.metadatareader', '.*\.tsv\>'));
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
verifyEqual(testCase, out.silent_loss.vacuous_field_count, 0);
verifyEqual(testCase, out.summary.fragment_count, 0);

out = runJValidated(daqsystemV1('', {'md_id_1'}));
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
verifyEqual(testCase, out.silent_loss.vacuous_field_count, 0);
verifyEqual(testCase, out.summary.fragment_count, 0);

% AND THE CORPUS SHAPE, added 2026-08-12 with the second software edge. This is
% the check condition 1 of the signed decision asks for by name
% (V_eta_daq_family_decisions.md:273 -- "check those edge names BY NAME in the
% silentLoss output rather than trusting quarantine=0"): every edge on
% acquisition_system is OPTIONAL and +did2/+validate/references.m:90 SKIPS empty
% edges, so quarantine_count alone cannot see a `software_id` that was declared
% and left blank.
out = runJValidated(daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}));
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
verifyEqual(testCase, out.silent_loss.vacuous_field_count, 0);
verifyEqual(testCase, out.summary.fragment_count, 0);
end

function v = depValues(doc, name)
% every value of a repeated edge, in order (#88 repeats one edge name)
v = {};
deps = doc.get('depends_on');
for k = 1:numel(deps)
    if strcmp(char(deps(k).name), name)
        if isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
            v{end+1} = char(deps(k).document_id); %#ok<AGROW>
        elseif isfield(deps(k), 'value')
            v{end+1} = char(deps(k).value); %#ok<AGROW>
        end
    end
end
end

function v = filePatternsExpected(pattern)
% the stored file parameter: the char `file_regex`, or on a flat schema that
% renames it the one-entry list `file_patterns` ([field renames for
% consistency], did-schema #414; did2.schema.renamedField)
v = pattern;
if ~strcmp(did2.schema.renamedField('epoch_parameter_reader', 'file_regex'), 'file_regex')
    v = {pattern};
end
end
