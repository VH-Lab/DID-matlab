function tests = testRawV1RoundTripTreatment
%TESTRAWV1ROUNDTRIPTREATMENT The treatment family read as raw v1, and its
%   round trip: treatment, treatment_drug, treatment_transfer, virus_injection.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes) and [migration reliability
%   practices] (a) (a round trip per class, did2.convert.roundtrip.check). The
%   test of the round trip is [lossless means round trip]; equivalent spellings
%   are [spelling is notation].
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (3cb19a8; tests/+did2/fixtures/ndi_templates, copied verbatim) in
%   the shapes NDI's WRITERS give them (the writer wins over the template), and
%   pass through jsonencode/jsondecode as a corpus delivers them:
%
%     treatment           +NDIMaker/treatmentMaker create_treatment_doc
%                         (+vhlab/treatmentTable.m's grating hours; a ChEBI
%                         substance at an UBERON site), table2treatment (the
%                         `manipulation_id` group link), +haley/doImport (food
%                         restriction onset), +dabrowska/doImport (target
%                         location)
%     treatment_drug      treatmentMaker create_treatment_drug_doc with
%                         +birren/TreatmentCreator.m's chronic CNO row (writes
%                         `location_ontologyName`, the offset and duration)
%     virus_injection     treatmentMaker create_virus_injection_doc with
%                         +birren/TreatmentCreator.m's neuronal DREADD row, and
%                         a body-site row
%     treatment_transfer  treatmentMaker create_treatment_transfer_doc with
%                         +babu/TreatmentCreator.m's pick row (a timestamp, and
%                         NaN where no transfer time was recorded): ALWAYS
%                         carried whole as v1 ([treatment transfer stays v1],
%                         Jess Haley, 2026-10-27)
%
%   Also built here, Decided by Jess Haley, 2026-10-27: [treatment groups are a
%   dataset decision] (a treatment with a `manipulation_id` link is carried,
%   needs_mapping) and [treatment location name is the node] (the writer's
%   `location_ontologyName` and the template's `location_ontologyNode` are one
%   field; both, differing, carry the document as malformed).
%
%   Every writer shape below converts or carries exactly as before the switch
%   (testTheSwitchChangesNoConvertedTreatment), and its round trip reports
%   nothing invented or unplaced. WHAT V2 DOES NOT KEEP is listed, per fixture,
%   as KNOWN FINDINGS (knownFindings): open questions for the team, not rules
%   made here. Each fixture's lost paths must be EXACTLY its listed findings,
%   so a new loss fails, and so does a finding that stops being one.
tests = functiontests(localfunctions);
end

% ===================== the known findings ===============================

function f = knownFindings()
% One row per v1 field a writer-shaped document loses today. Open questions,
% reported to the team; nothing here is decided. {fixture, path, why}
%
% INVERTED 2026-10-29: the four rows "no migrator reads the offset time" / "no
% migrator reads the duration" of 'Birren CNO in the bath' and 'treatmentMaker
% drug at an UBERON site' are gone. [drug end and duration on the anchor]
% (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md) writes them to the anchor's `value.end` and
% `value.duration`, so both fixtures now round trip them
% (testADrugsOffsetAndDurationAreItsAnchorsEndAndDuration).
%
% INVERTED 2026-10-29: the row 'virus at V1' virus_injection.virusLocation_name
% ("the writer's label "v1" is kept nowhere") is gone. [term names compare by
% node] (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): a v1 term name that differs from the
% registry label of the same node is notation, and the round trip compares
% terms by node (testAVirusSiteNameComparesByNode).
%
% INVERTED 2026-10-30: the two rows "no migrator reads the postnatal day"
% ('Birren DREADD virus in the bath', 'virus at V1',
% virus_injection.virus_AdministrationPND) are gone. [age at injection is an
% observation] (Decided by Jess Haley, 2026-10-27) with [age is NCIT Age]
% (2026-10-30, did-schema V_eta_go_forward_class_audit.md) write it as an Age
% observation of the subject on the injection's time reference, so both
% fixtures round trip it (testTheVirusPostnatalDayIsAnAgeObservation).
f = cell(0, 3);
end

function paths = findingsFor(fixture)
f = knownFindings();
paths = reshape(sort(f(strcmp(f(:, 1), fixture), 2)), 1, []);
end

% ===================== the writer shapes round trip ======================

function testTreatmentWriterShapesRoundTrip(testCase)
roundTripCases(testCase, { ...
    'vhlab grating hours', vhlabHours(), false; ...
    'ChEBI substance at an UBERON site', muscimolAtV1(), true; ...   % INVERTED 2026-11-26: a CURIE string_value carries (code audit batch 1, C4)
    'table2treatment group link', groupLinked(), true; ...
    'Haley food restriction onset', haleyOnset(), true; ...
    'Dabrowska target location', dabTarget(), true});
end

function testTreatmentDrugWriterShapesRoundTrip(testCase)
% [durations and text offsets carried as v1 until their import] (carry-192,
% Jess Haley, 2026-12-02): on the time model's schema both writer shapes state
% a duration, so both are carried whole as v1
roundTripCases(testCase, { ...
    'Birren CNO in the bath', birrenCno(), true; ...
    'treatmentMaker drug at an UBERON site', drugAtSite(), true});
end

function testVirusInjectionWriterShapesRoundTrip(testCase)
% [Birren construct name carried for mapping] (Decided by Jess Haley,
% 2026-12-01, did-schema did_v2_go_forward_class_audit.md): Birren's writer
% shape holds a construct name in the Addgene slot, so it is carried whole as
% v1; the same document with the number its dataset map gives is converted.
roundTripCases(testCase, { ...
    'Birren DREADD virus in the bath', birrenVirus(), true; ...
    'Birren DREADD virus by its Addgene number', birrenVirusById(), false; ...
    'virus at V1', virusAtV1(), false});
end

function testWriterShapesOnTheTimeModel(testCase)
% step 3 of the time-model pass (did-schema #306): the same writer shapes, on
% the schema that declares the time model with today's time classes retired
timeModelCases(testCase, { ...
    'vhlab grating hours', vhlabHours(); ...
    'ChEBI substance at an UBERON site', muscimolAtV1(); ...
    'table2treatment group link', groupLinked(); ...
    'Haley food restriction onset', haleyOnset(); ...
    'Dabrowska target location', dabTarget(); ...
    'Birren CNO in the bath', birrenCno(); ...
    'treatmentMaker drug at an UBERON site', drugAtSite(); ...
    'Birren DREADD virus in the bath', birrenVirus(); ...
    'Birren DREADD virus by its Addgene number', birrenVirusById(); ...
    'virus at V1', virusAtV1(); ...
    'Babu pick transfer', babuTransfer(-72000)});
end

function testADrugWithoutADurationIsAReadingOnTheTimeModel(testCase)
% THE TIME MODEL ONLY (did-schema #306; today's schema is covered by
% testADrugsOffsetAndDurationAreItsAnchorsEndAndDuration and
% testADrugsUtcEndIsNormalisedWithItsStart). [old time classes retire as the
% new value lands]: a drug whose onset and offset are ISO date-times and which
% states no duration is converted; its time is one `time_reference` (no
% absolute_time_reference), and the round trip rebuilds the onset and offset
% as written and invents nothing.
for c = {birrenCno(), drugAtSite()}
    v1 = statesNoDuration(c{1});
    v1 = jsondecode(jsonencode(v1));
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine);
    verifyEmpty(testCase, out.passthrough, 'converted, not carried');
    classes = cellfun(@(d) d.className(), out.migrated, 'UniformOutput', false);
    verifyTrue(testCase, any(strcmp(classes, 'time_reference')), strjoin(classes, ', '));
    verifyFalse(testCase, any(ismember(classes, {'absolute_time_reference', 'relative_time_reference'})));
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, any(strcmp('treatment_drug.administration_onset_time', r.matched)), ...
        'the onset round trips as written');
    verifyTrue(testCase, any(strcmp('treatment_drug.administration_offset_time', r.matched)), ...
        'the offset round trips as written');
    verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
end
end

function testABirrenConstructNameIsCarriedForMapping(testCase)
% [Birren construct name carried for mapping] (Decided by Jess Haley,
% 2026-12-01): "a virus_injection whose Addgene slot holds a construct name,
% not a number ... is carried whole as v1 (needs_mapping) by generic
% migration"; a number in the same slot is converted (testMigratorsJ).
[carried, notes, out] = did2.unittest.helpers.carryNote({birrenVirus()});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-184] needs_mapping'), notes);
verifyTrue(testCase, contains(notes, 'AddGene:AAV9-hSyn-hM3D(Gq)-mCherry'), notes);
[carried2, ~, out2] = did2.unittest.helpers.carryNote({birrenVirusById()});
verifyEmpty(testCase, out2.quarantine);
verifyFalse(testCase, carried2, 'an Addgene number is converted');
end

function testTreatmentTransferWriterShapesRoundTrip(testCase)
roundTripCases(testCase, { ...
    'Babu pick transfer', babuTransfer(-72000), true; ...
    'Babu transfer, no time', babuTransfer(NaN), true});
end

function testEveryKnownFindingNamesAFixtureThatIsRun(testCase)
% a finding whose fixture is not round-tripped would never fail
f = knownFindings();
names = {'Birren CNO in the bath', 'treatmentMaker drug at an UBERON site', ...
    'Birren DREADD virus in the bath', 'virus at V1'};
for k = 1:size(f, 1)
    verifyTrue(testCase, any(strcmp(f{k, 1}, names)), f{k, 1});
end
end

function testAVirusSiteNameComparesByNode(testCase)
% INVERTED 2026-10-29 from the known finding 'virus at V1'
% virus_injection.virusLocation_name. [term names compare by node] (Decided by
% Jess Haley, 2026-10-29, did-schema V_eta_go_forward_class_audit.md): the
% writer's "V1" and the registry label of UBERON:0002436 name one term
v1 = virusAtV1();
r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
verifyTrue(testCase, any(strcmp('virus_injection.virusLocation_name', r.equivalent)), ...
    'the site name is compared by its node');
verifyFalse(testCase, any(strcmp('virus_injection.virusLocation_name', {r.lost.path})));
verifyTrue(testCase, any(strcmp('virus_injection.virusLocation_OntologyName', ...
    [r.matched, r.equivalent])), 'the node itself is compared');
% a different node is still a loss: the name follows its node, it does not
% replace it
w = v1;
w.virus_injection.virusLocation_OntologyName = 'UBERON:0001880';
out = runRaw(w);
bad = out.migrated;
r2 = did2.convert.roundtrip.check(v1, bad);
verifyTrue(testCase, any(strcmp('virus_injection.virusLocation_OntologyName', {r2.lost.path})), ...
    'a site of another node is lost on the node path');
end

function testTheVirusPostnatalDayIsAnAgeObservation(testCase)
% [age at injection is an observation] / [age is NCIT Age] (Jess Haley,
% 2026-10-27 / 2026-10-30): the PND is an observation of the injected subject,
% value kind time (the age in days), variable NCIT:C25150, on the same time
% reference as the injection; the round trip reads it back
cases = {'Birren DREADD virus by its Addgene number', birrenVirusById(), 3; ...
    'virus at V1', virusAtV1(), 21};
for k = 1:size(cases, 1)
    [label, v1, days] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    manip = [];
    age = [];
    for j = 1:numel(out.migrated)
        s = out.migrated{j}.toStruct();
        cn = char(s.document_class.class_name);
        if strcmp(cn, 'manipulation')
            manip = s;
        elseif strcmp(cn, 'observation') && isfield(s, 'time')
            age = s;
        end
    end
    assertNotEmpty(testCase, manip, [label ': no manipulation']);
    assertNotEmpty(testCase, age, [label ': no age observation']);
    verifyEqual(testCase, char(did2.document.blockOf(age, 'statement').variable.node), 'NCIT:C25150', label);
    verifyEqual(testCase, getfield(did2.unittest.helpers.valueCell(age), {1}, 'source_numeric'), days, label);   % the new numeric shape
    verifyEqual(testCase, getfield(did2.unittest.helpers.valueCell(age), {1}, 'seconds'), days * 86400, label);
    verifyEqual(testCase, char(getfield(did2.unittest.helpers.valueCell(age), {1}, 'source_unit', 'name')), 'day', label);
    verifyEqual(testCase, char(getfield(did2.unittest.helpers.valueCell(age), {1}, 'source_unit', 'node')), 'om:day', label);
    % the age is the injected SUBJECT's; a dose at a body site is about the
    % site's region part, `part_of` that subject ([region part ids computed],
    % VH-Lab/DID-matlab #488), so the age is compared with the v1 subject
    verifyEqual(testCase, edgeOf(age, 'entity_id'), edgeOf(v1, 'subject_id'), label);
    verifyEqual(testCase, edgeOf(age, 'time_reference_id'), ...
        edgeOf(manip, 'time_reference_id'), [label ': the injection''s time reference']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, any(strcmp('virus_injection.virus_AdministrationPND', r.matched)), ...
        [label ': the postnatal day reads back']);
end
end

function testAPostnatalDayOfZeroIsNotStated(testCase)
% [postnatal day 0 not stated] (Decided by Jess Haley, 2026-11-01, did-schema
% did_v2_go_forward_class_audit.md; docs/V2_PLAN.md G68): "treat a 0 as 'not
% stated', so it's recorded as a missing fact rather than an age". The Age
% observation has no value and the run's migration report lists `time.value`
% as a gap ([migration record], 2026-11-01); the round
% trip reads the template's 0 back.
v1 = virusAtV1();
v1.virus_injection.virus_AdministrationPND = 0;
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
age = [];
for j = 1:numel(out.migrated)
    s = out.migrated{j}.toStruct();
    % by its value kind, in either layout: a flat observation with no value
    % stated has no `time` cell at all (did-schema #414)
    [~, kind] = did2.convert.statementKind(s);
    if strcmp(char(s.document_class.class_name), 'observation') && strcmp(kind, 'time')
        age = s;
    end
end
assertNotEmpty(testCase, age, 'the missing age is still an Age observation');
verifyEqual(testCase, char(did2.document.blockOf(age, 'statement').variable.node), 'NCIT:C25150');
ageValue = did2.unittest.helpers.valueCell(age);
verifyTrue(testCase, isempty(ageValue) || ...
    (isstruct(ageValue) && ~any(isfield(ageValue, {'seconds', 'source_value', 'source_numeric'}))), ...
    'no age is stated');
verifyTrue(testCase, any(strcmp(did2.build.gapPath('time.value', 'observation', 'ValueKind', 'time'), ...
    did2.schema.reportedGaps(age))), 'the migration report lists the missing age');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, any(strcmp('virus_injection.virus_AdministrationPND', r.matched)), ...
    'the template''s 0 reads back');
end

function ids = edgeOf(s, name)
ids = {};
for k = 1:numel(s.depends_on)
    if ~strcmp(char(s.depends_on(k).name), name); continue; end
    if isfield(s.depends_on(k), 'document_id') && ~isempty(s.depends_on(k).document_id)
        ids{end+1} = char(s.depends_on(k).document_id); %#ok<AGROW>
    elseif isfield(s.depends_on(k), 'value')
        ids{end+1} = char(s.depends_on(k).value); %#ok<AGROW>
    end
end
end

% ===================== what the round trip accounts for ==================

function testEveryTemplateFieldOfAConvertedDrugIsAccountedFor(testCase)
% the Birren row: each field the writer sets is matched, restated,
% equivalent, not set, exempt, or a listed finding
v1 = statesNoDuration(birrenCno());
r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
accounted = [r.matched, r.restated, r.equivalent, r.not_set, {r.lost.path}];
for p = {'base.id', 'base.session_id', 'base.name', 'base.datestamp', ...
        'depends_on(1).name', 'depends_on(1).value', ...
        'treatment_drug.location_ontologyName', 'treatment_drug.location_name', ...
        'treatment_drug.mixture_table', 'treatment_drug.administration_onset_time', ...
        'treatment_drug.administration_offset_time', ...
        'treatment_drug.administration_duration', 'document_class.class_name'}
    verifyTrue(testCase, any(strcmp(p{1}, accounted)), ...
        sprintf('%s is not accounted for', p{1}));
end
verifyTrue(testCase, any(strcmp('treatment_drug.mixture_table', [r.matched, r.equivalent])), ...
    'the mixture table is rebuilt: as written, or row by row');
verifyTrue(testCase, any(strcmp('treatment_drug.location_name', r.restated)), ...
    'an immersion''s location is the bath');
end

function testADrugsOffsetAndDurationAreItsAnchorsEndAndDuration(testCase)
% INVERTED 2026-10-29 from the knownFindings rows "no migrator reads the
% offset time" / "no migrator reads the duration". [drug end and duration on
% the anchor] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): "`administration_offset_time` ->
% `absolute_time_reference.value.end`; `administration_duration` ->
% `absolute_time_reference.value.duration`". The Birren row writes local times
% (no Z) and the duration in days (NDI-matlab main +birren/TreatmentCreator.m
% "newRow{12} = 2; % duration in days").
verifyCarriedForItsDuration(testCase, birrenCno());
end

function testADrugsUtcEndIsNormalisedWithItsStart(testCase)
% [drug end and duration on the anchor]: with UTC times (the template's
% "YYYY-MM-DDThh:mm:ssZ"), the end is normalised like the start, and the three
% agree (rule end_consistent: end = start + duration)
v1 = drugAtSite();
v1.treatment_drug.administration_onset_time = '2024-06-01T09:15:00Z';
v1.treatment_drug.administration_offset_time = '2024-06-01T09:16:00Z';
v1.treatment_drug.administration_duration = 1/1440;
v1 = jsondecode(jsonencode(v1));
verifyCarriedForItsDuration(testCase, v1);
end

function testADrugsDisagreeingUtcTimesAreCarried(testCase)
% INVERTED 2026-10-29 from testADrugsDisagreeingUtcTimesWriteNoEndOrDuration
% (which pinned: the anchor is written without its end and duration, and the
% round trip reports both lost). [drug times that disagree need mapping]
% (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): "a v1 `treatment_drug` whose onset, offset
% and duration disagree is carried whole as v1 `needs_mapping`, nothing chosen
% silently". Disagree is what the rule end_consistent rejects (checkRules.m
% endConsistent): the end before the start, or end - start not the duration
% to 1 ms. The note cites register row carry-127 (did-schema 64ad58b8; until
% then this test pinned "no register row yet").
base = drugAtSite();
base.treatment_drug.administration_onset_time = '2024-06-01T09:15:00Z';
base.treatment_drug.administration_offset_time = '2024-06-01T09:16:00Z';
durationWrong = base;
durationWrong.treatment_drug.administration_duration = 1;   % a day, not a minute
endFirst = base;
endFirst.treatment_drug.administration_offset_time = '2024-06-01T09:14:00Z';
endFirst.treatment_drug.administration_duration = [];
offBy2ms = base;
offBy2ms.treatment_drug.administration_duration = (60 + 2e-3) / 86400;
cases = {'duration disagrees', durationWrong; 'end before start', endFirst; ...
    'off by 2 ms', offBy2ms};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    v1 = jsondecode(jsonencode(v1));
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEqual(testCase, numel(out.passthrough), 1, [label ': carried whole as v1']);
    assertEqual(testCase, numel(out.migrated), 1, label);
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
        'did_v1', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    n = out.summary.migration_notes.carried_as_v1;
    verifyTrue(testCase, contains(n.distinct_details{1}, ...
        '[drug times that disagree need mapping]'), [label ': ' n.distinct_details{1}]);
    verifyTrue(testCase, startsWith(n.distinct_details{1}, '[carry-127] needs_mapping: '), label);
    verifyEqual(testCase, n.register_rows, {'carry-127'}, label);
end
% within 1 ms agrees (the rule's tolerance): converted
ok = base;
ok.treatment_drug.administration_duration = (60 + 5e-4) / 86400;
ok = jsondecode(jsonencode(ok));
verifyCarriedForItsDuration(testCase, ok);
end

function testADrugsEndWithoutStartIsCarried(testCase)
% [drug end without start needs mapping] (Decided by Jess Haley, 2026-10-29,
% did-schema V_eta_go_forward_class_audit.md): "a v1 `treatment_drug` with an
% offset or a duration but no onset is carried whole as v1 `needs_mapping`"
% (NDI-matlab main +setup/+NDIMaker/treatmentMaker.m copies the three
% independently, so a writer produces it). The note cites register row
% carry-127 (did-schema 64ad58b8; until then this test pinned "no register
% row yet").
offsetOnly = drugAtSite();
offsetOnly.treatment_drug.administration_onset_time = '';
offsetOnly.treatment_drug.administration_duration = [];
durationOnly = drugAtSite();
durationOnly.treatment_drug.administration_onset_time = '';
durationOnly.treatment_drug.administration_offset_time = '';
both = drugAtSite();
both.treatment_drug.administration_onset_time = '';
cases = {'offset only', offsetOnly; 'duration only', durationOnly; 'both', both};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    v1 = jsondecode(jsonencode(v1));
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEqual(testCase, numel(out.passthrough), 1, [label ': carried whole as v1']);
    assertEqual(testCase, numel(out.migrated), 1, label);
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
        'did_v1', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    n = out.summary.migration_notes.carried_as_v1;
    verifyTrue(testCase, contains(n.distinct_details{1}, ...
        '[drug end without start needs mapping]'), [label ': ' n.distinct_details{1}]);
    verifyTrue(testCase, startsWith(n.distinct_details{1}, '[carry-127] needs_mapping: '), label);
    verifyEqual(testCase, n.register_rows, {'carry-127'}, label);
end
% none of the three (the template's [] and a JSON null duration): converted,
% anchored at the session
none = drugAtSite();
none.treatment_drug.administration_onset_time = '';
none.treatment_drug.administration_offset_time = '';
none.treatment_drug.administration_duration = NaN;
none = jsondecode(jsonencode(none));
out = runRaw(none);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'no times at all: converted');
end

function testADilutionOfZeroIsRestatedAndAnyOtherIsNot(testCase)
% [virus-location]: "A dilution of 0 is treated as not recorded (NaN)"
v1 = birrenVirusById();
r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
verifyTrue(testCase, any(strcmp('virus_injection.dilution', r.restated)));
end

% ===================== the round trip can fail ===========================

function testAChangedMixtureRowIsReportedLost(testCase)
% the row-by-row comparison is not a pass-through: a different amount fails
v1 = birrenCno();
out = runRaw(v1);
v1b = v1;
v1b.treatment_drug.mixture_table = strrep(v1.treatment_drug.mixture_table, '1e-05', '2e-05');
r = did2.convert.roundtrip.check(v1b, out.migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('treatment_drug.mixture_table', {r.lost.path})));
end

function testADroppedChemicalIsReported(testCase)
v1 = statesNoDuration(birrenCno());
out = runRaw(v1);
kept = out.migrated;
for k = numel(kept):-1:1
    if strcmp(kept{k}.className(), 'chemical')
        kept(k) = [];
        break;
    end
end
r = did2.convert.roundtrip.check(v1, kept);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

function testABathNodeThatIsNotTheBathIsReportedLost(testCase)
% the restatement is the bath only: a virus "in the bath" by its name whose
% node names something else loses that node
v1 = birrenVirusById();
v1.virus_injection.virusLocation_OntologyName = 'NCIm:C9999999';
out = runRaw(v1);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('virus_injection.virusLocation_OntologyName', {r.lost.path})));
end

% ===================== [treatment units corrected like baths] ===========

function testATreatmentMolarUnitIsCorrectedAndReversed(testCase)
% Decided by Jess Haley, 2026-11-30 [treatment units corrected like baths]
% (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486,
% answer "9. A"): the bath unit table applies to a v1 drug treatment.
% Birren's OM:MolarVolumeUnit "Molar" is written as om:molar "molar", in an
% immersion (the bath) and in a dose (a body site), OM:MolarVolumeUnit is
% written nowhere, and the round trip rebuilds v1's unit exactly.
sites = {'NCIm:C0179246', 'bath'; 'UBERON:0001179', 'peritoneal cavity'};
for s = 1:size(sites, 1)
    v1 = statesNoDuration(birrenCno());
    v1.treatment_drug.location_ontologyName = sites{s, 1};
    v1.treatment_drug.location_name = sites{s, 2};
    label = sites{s, 2};
    out = runRaw(v1);
    assertEmpty(testCase, out.quarantine, [label ': quarantined']);
    conc = concentrationOf(testCase, out);
    verifyEqual(testCase, conc.source_unit.node, 'om:molar', label);
    verifyEqual(testCase, conc.source_unit.name, 'molar', label);
    verifyEqual(testCase, conc.molar, 1e-5, 'AbsTol', 1e-15, [label ': the canonical']);
    txt = strjoin(cellfun(@(d) jsonencode(d.toStruct()), out.migrated, 'UniformOutput', false), ' ');
    verifyEmpty(testCase, strfind(txt, 'OM:MolarVolumeUnit'), [label ': OM:MolarVolumeUnit was written']);
    back = did2.convert.roundtrip.treatment_drug(structsOf(out.migrated));
    rows = tableRowsOf(back.treatment_drug.mixture_table);
    assertEqual(testCase, numel(rows), 1, [label ': rows rebuilt']);
    verifyEqual(testCase, rows(1).unode, 'OM:MolarVolumeUnit', [label ': v1''s unit node']);
    verifyEqual(testCase, rows(1).uname, 'Molar', [label ': v1''s unit name']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried, label);
    verifyEmpty(testCase, r.lost, sprintf('%s: lost %s', label, describeLost(r)));
end
% a row matches ignoring case: OM:MolarVolumeUnit "molar" is corrected too
v1 = statesNoDuration(birrenCno());
v1.treatment_drug.mixture_table = strrep(v1.treatment_drug.mixture_table, ',Molar', ',molar');
out = runRaw(v1);
conc = concentrationOf(testCase, out);
verifyEqual(testCase, conc.source_unit.node, 'om:molar', 'lower-case molar');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEmpty(testCase, r.lost, describeLost(r));
end

function testATreatmentMolarUnitComparisonReadsTheUnit(testCase)
% CONTROL for the comparison through the table: a v1 unit the table does not
% write as om:molar is still reported lost against the same output
v1 = birrenCno();
out = runRaw(v1);
v1b = v1;
v1b.treatment_drug.mixture_table = strrep(v1.treatment_drug.mixture_table, ...
    'OM:MolarVolumeUnit,Molar', 'OM:MolarVolumeUnit,mM');
verifyNotEqual(testCase, v1b.treatment_drug.mixture_table, v1.treatment_drug.mixture_table, ...
    'the fixture changed the unit');
r = did2.convert.roundtrip.check(v1b, out.migrated);
verifyTrue(testCase, any(strcmp('treatment_drug.mixture_table', {r.lost.path})), describeLost(r));
end

function testATreatmentMolarVolumeUnitUnderAnotherNameIsAsGiven(testCase)
% CONTROL: OM:MolarVolumeUnit under another name ("pM") states another unit
% and is not in the table: it is written as given. "pM" is not a unit the
% unit table converts (jSourceUnit), so the treatment is carried whole as v1
% under carry-155, its mixture table unchanged.
% CHANGED 2026-12-31: the other name was "mM" until om:millimolar was
% registered ([common units are registered], Jess Haley, 2026-12-27) and
% jSourceUnit gained its row; om:picomolar is not registered, so "pM" is the
% same case.
u = did2.convert.bathTermCorrections('unit', 'OM:MolarVolumeUnit', 'pM');
verifyEqual(testCase, u.node, 'OM:MolarVolumeUnit');
verifyEqual(testCase, u.name, 'pM');
v1 = statesNoDuration(birrenCno());
v1.treatment_drug.mixture_table = strrep(v1.treatment_drug.mixture_table, ...
    'OM:MolarVolumeUnit,Molar', 'OM:MolarVolumeUnit,pM');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried, 'carried whole as v1');
verifyEmpty(testCase, r.lost, describeLost(r));
d = strjoin(cellstr(out.summary.migration_notes.carried_as_v1.distinct_details), ' || ');
verifyNotEmpty(testCase, strfind(d, '[carry-155]'), d);
verifyNotEmpty(testCase, strfind(d, '"pM"'), d);
end

function testATreatmentNonMolarUnitIsUnchanged(testCase)
% CONTROL: a unit the table does not name is written as before, and round
% trips exactly: Babu's percent volume per volume (NCIT:C48571) as an
% ingredient's concentration, and the treatmentMaker drug's mg/kg as the
% dose's amount per body mass. Babu's isoamylol (CHEBI:15837) is registered
% ([fixture diluent and odorant terms registered], Jess Haley, 2026-12-02)
v1 = statesNoDuration(birrenCno());
v1.treatment_drug.location_ontologyName = 'UBERON:0001179';
v1.treatment_drug.location_name = 'peritoneal cavity';
v1.treatment_drug.mixture_table = sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'CHEBI:15837,isoamylol,10,NCIT:C48571,Percent Volume per Volume\n']);
out = runRaw(v1);
assertEmpty(testCase, out.quarantine);
conc = concentrationOf(testCase, out);
given = did2.convert.registeredTerm('NCIT:C48571', 'Percent Volume per Volume');
verifyEqual(testCase, conc.source_unit.node, given.node);
verifyEqual(testCase, conc.source_unit.name, given.name);
back = did2.convert.roundtrip.treatment_drug(structsOf(out.migrated));
rows = tableRowsOf(back.treatment_drug.mixture_table);
assertEqual(testCase, numel(rows), 1);
verifyEqual(testCase, rows(1).unode, 'NCIT:C48571');
verifyEqual(testCase, rows(1).uname, given.name);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEmpty(testCase, r.lost, describeLost(r));
% the mg/kg dose amount
v2 = statesNoDuration(drugAtSite());
out2 = runRaw(v2);
assertEmpty(testCase, out2.quarantine);
back2 = did2.convert.roundtrip.treatment_drug(structsOf(out2.migrated));
rows2 = tableRowsOf(back2.treatment_drug.mixture_table);
assertEqual(testCase, numel(rows2), 1);
given2 = did2.convert.registeredTerm('SNOMED:396163008', 'mg/kg');
verifyEqual(testCase, rows2(1).unode, given2.node);
verifyEqual(testCase, rows2(1).uname, given2.name);
r2 = did2.convert.roundtrip.check(v2, out2.migrated);
verifyEmpty(testCase, r2.lost, describeLost(r2));
end

function conc = concentrationOf(testCase, out)
% the first ingredient's concentration of the one formulation in OUT
conc = [];
n = 0;
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    if strcmp(b.document_class.class_name, 'formulation')
        n = n + 1;
        ing = did2.unittest.helpers.valueCell(b).ingredients;
        if iscell(ing); e = ing{1}; else; e = ing(1); end
        conc = e.concentration;
    end
end
assertEqual(testCase, n, 1, 'one formulation');
end

function c = structsOf(docs)
c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
end

function rows = tableRowsOf(raw)
% a mixture_table text's rows {node, name, unode, uname}, the header skipped
rows = struct('node', {}, 'name', {}, 'unode', {}, 'uname', {});
lines = regexp(char(raw), '\r?\n', 'split');
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line); continue; end
    cols = regexp(line, '("([^"]|"")*"|[^,]*)(,|$)', 'tokens');
    cols = cellfun(@(c) unquoteCell(c{1}), cols, 'UniformOutput', false);
    if strcmpi(cols{1}, 'ontologyName'); continue; end
    while numel(cols) < 5; cols{end+1} = ''; end %#ok<AGROW>
    rows(end+1) = struct('node', cols{1}, 'name', cols{2}, 'unode', cols{4}, ...
        'uname', cols{5}); %#ok<AGROW>
end
end

function t = unquoteCell(t)
t = strtrim(t);
if numel(t) >= 2 && t(1) == '"' && t(end) == '"'
    t = strrep(t(2:end-1), '""', '"');
end
end

% ===================== the switch changes nothing converted ==============

function testALegacyIdentityBlockConverts(testCase)
% a pre-2023 treatment whose identity is only in `ndi_document` (the 2020
% vintage: id and session_id spelled as `base` spells them): the raw migrator
% reads it through readBase, and its minted ids are deterministic
% (did2.convert.mintKey keys a base-less document on its legacy id)
v1 = vhlabHours();
legacy = struct('id', v1.base.id, 'session_id', v1.base.session_id, ...
    'name', '', 'type', '', 'datestamp', v1.base.datestamp, 'database_version', 1);
v1 = rmfield(v1, 'base');
v1.ndi_document = legacy;
% both runs share one run time: a document with no source datestamp of its own
% (the time model's shared session time) carries the run's time ([no invented
% values], Jess Haley, 2026-10-25; did2.convert.migrationTime), and the
% subject here is the minted ids, not the clock
if isempty(did2.convert.migrationTime('get'))
    did2.convert.migrationTime('pin');
    unpin = onCleanup(@() did2.convert.migrationTime('unpin')); %#ok<NASGU>
end
raw = runRaw(v1);
again = runRaw(v1);
verifyEmpty(testCase, raw.quarantine);
verifyGreaterThan(testCase, numel(raw.migrated), 0);
verifyEqual(testCase, numel(raw.migrated), numel(again.migrated));
for j = 1:min(numel(raw.migrated), numel(again.migrated))
    verifyTrue(testCase, isequaln(raw.migrated{j}.toStruct(), again.migrated{j}.toStruct()), ...
        sprintf('document %d differs between two runs', j));
end
end

function testAWriterShapedDrugAtABodySiteIsADoseAtThatSite(testCase)
% INVERTS testAWriterShapedDrugAtABodySiteCarriesForItsNodeSpelling.
% [treatment location name is the node] (Decided by Jess Haley, 2026-10-27,
% did-schema V_eta_go_forward_class_audit.md): treatmentMaker writes the node as
% `location_ontologyName` (NDI-matlab main +setup/+NDIMaker/treatmentMaker.m
% line 163), the template as `location_ontologyNode`; they are one field, so the
% writer's UBERON site is read and the drug is a dose at that site (it was
% carried, carry-028, because only the template spelling was read)
out = runRaw(statesNoDuration(drugAtSite()));
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted, not carried');
% the dose is about the site's region part ([region part ids computed],
% VH-Lab/DID-matlab #488): one anatomical-structure assertion names the site,
% and no site observation is left
sites = {};
nObs = 0;
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    if strcmp(b.document_class.class_name, 'observation') && isfield(b, 'term')
        nObs = nObs + 1;
    end
    if strcmp(b.document_class.class_name, 'assertion') && isfield(b, 'term') ...
            && strcmpi(did2.document.blockOf(b, 'statement').variable.node, 'UBERON:0000061')
        sites{end+1} = char(did2.unittest.helpers.valueCell(b).node); %#ok<AGROW>
    end
end
verifyEqual(testCase, numel(sites), 1, 'one region part kind assertion');
verifyEqual(testCase, nObs, 0, 'no site observation');
verifyTrue(testCase, any(strcmpi(sites, 'UBERON:0001179')), strjoin(sites, ', '));
end

function testBothLocationSpellingsDifferingCarryTheDrugAsMalformed(testCase)
% [treatment location name is the node]: "a document holding both with
% different values is carried whole as v1, kind `malformed`" (carry-110)
v1 = statesNoDuration(drugAtSite());
v1.treatment_drug.location_ontologyNode = 'UBERON:0002436';
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.passthrough), 1, 'carried');
emitted = out.migrated{1}.toStruct();
emitted.document_class = rmfield(emitted.document_class, 'schema_version');
verifyTrue(testCase, isequaln(emitted, v1), 'the carry is not the v1 source');
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-110] malformed: '), d);
% the same node under both spellings (prefix case aside) is one statement
v1.treatment_drug.location_ontologyNode = 'uberon:0001179';
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough, 'equal nodes: converted');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEmpty(testCase, r.invented, strjoin(r.invented, ', '));
verifyFalse(testCase, any(strcmp({r.lost.path}, 'treatment_drug.location_ontologyNode')));
verifyFalse(testCase, any(strcmp({r.lost.path}, 'treatment_drug.location_ontologyName')));
end

function testAGroupLinkedTreatmentIsCarriedForItsDataset(testCase)
% [treatment groups are a dataset decision] (Decided by Jess Haley,
% 2026-10-27): a treatment with a `manipulation_id` link (table2treatment's
% group) is carried whole as v1, needs_mapping; without the link it converts
v1 = jsondecode(jsonencode(groupLinked()));
out = runRaw(v1);
assertEqual(testCase, numel(out.passthrough), 1, 'carried');
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-108] needs_mapping: '), d);
verifyTrue(testCase, contains(d, '41268b6f5c6a3d4e_7a00000000000001'), d);
out = runRaw(jsondecode(jsonencode(vhlabHours())));
verifyEmpty(testCase, out.passthrough, 'no link: converted');
end

function testAnEyeOpeningIsTimed(testCase)
% [eye opening is timed] (Decided by Jess Haley, 2026-12-16, did-schema
% did_v2_go_forward_class_audit.md): "a natural eye opening is a timed
% observation of the animal; a premature eye opening is a timed manipulation
% of the animal; a premature eye opening's unexplained number is carried as
% needs_mapping for a dataset import to name, and the document itself
% migrates; the four terms are registered and the old ids read as their new
% ones". Each was carried whole as v1 (carry-022; the group-linked one
% carry-108). The 20211116 shape (old id, no number), Soph's premature shape
% (25), and the 20211116 one with a group link. The no-number shape twice:
% after a JSON round that writes its NaN as null, and with the literal NaN
% the corpus file holds (DID-matlab corpus run 50704017720: 20211116's two
% read back as [], "v1 null rebuilt []"; Soph run 50474313599: 39).
roundTripCases(testCase, { ...
    'natural eye opening, old id', eyeNaturalOldId(), false; ...
    'natural eye opening, NaN as the corpus file holds it', eyeNaturalNaN(), false; ...
    'premature eye opening', eyePremature(), false; ...
    'natural eye opening, group linked', eyeNaturalGrouped(), false});
cases = { ...
    eyeNaturalOldId(), 'observation', 'EMPTY:0000197', {}; ...
    eyeNaturalNaN(), 'observation', 'EMPTY:0000197', {}; ...
    eyePremature(), 'manipulation', 'EMPTY:0000196', {'treatment.numeric_value', 25, 'carry-220'}; ...
    eyeNaturalGrouped(), 'observation', 'EMPTY:0000198', ...
        {'depends_on manipulation_id', '41268b6f5c6a3d4e_7a00000000000011', 'carry-221'}};
for k = 1:size(cases, 1)
    [v1, direction, node, field] = cases{k, :};
    id = v1.base.id;
    out = runRaw(v1);
    verifyEmpty(testCase, out.passthrough, [id ': carried']);
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), id);
    hit = cellfun(@(d) strcmp(char(did2.document.idOf(d.toStruct())), id), out.migrated);
    assertEqual(testCase, nnz(hit), 1, [id ': the statement keeps the v1 id']);
    st = out.migrated{hit}.toStruct();
    verifyEqual(testCase, char(st.document_class.class_name), direction, id);
    blk = did2.document.blockOf(st, 'statement');
    verifyEqual(testCase, char(blk.variable.node), node, [id ': the variable']);
    verifyEqual(testCase, char(did2.unittest.helpers.valueCell(out.migrated{hit}).node), ...
        node, [id ': the term value']);
    verifyNotEmpty(testCase, edgeOf(st, 'time_reference_id'), [id ': timed']);
    verifyEqual(testCase, edgeOf(st, 'entity_id'), {'subj_1'}, [id ': about the animal']);
    f = did2.convert.migrationReport('carriedFields', id);
    if isempty(field)
        verifyEmpty(testCase, f, [id ': a carried field']);
    else
        assertNumElements(testCase, f, 1, [id ': one carried field']);
        verifyEqual(testCase, f(1).field, field{1}, id);
        verifyEqual(testCase, f(1).value, field{2}, id);
        verifyEqual(testCase, f(1).carry, field{3}, id);
        verifyTrue(testCase, startsWith(f(1).reason, 'needs_mapping: '), f(1).reason);
    end
end
% a treatment of another term with a group link is still carried (carry-108)
out = runRaw(jsondecode(jsonencode(groupLinked())));
verifyEqual(testCase, numel(out.passthrough), 1, 'another group-linked treatment converted');
end

function testEveryTreatmentTransferIsCarriedWholeAsV1(testCase)
% [treatment transfer stays v1] (Decided by Jess Haley, 2026-10-27): the
% generic stage converts no treatment_transfer; each is carried whole as v1
% with a needs-mapping register row (carry-107), for the Babu
% reimport
fixtures = [{babuTransfer(-72000), babuTransfer(NaN)}, didSideFixtures()];
n = 0;
for k = 1:numel(fixtures)
    v1 = jsondecode(jsonencode(fixtures{k}));
    if ~strcmp(v1.document_class.class_name, 'treatment_transfer')
        continue;
    end
    n = n + 1;
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine);
    assertEqual(testCase, numel(out.migrated), 1);
    emitted = out.migrated{1}.toStruct();
    emitted.document_class = rmfield(emitted.document_class, 'schema_version');
    verifyTrue(testCase, isequaln(emitted, v1), 'the carry is not the v1 source');
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-107] needs_mapping: '), d);
end
verifyEqual(testCase, n, 3, 'the transfer fixtures were found');
end

% ===================== helpers =========================================

function timeModelCases(testCase, cases)
%TIMEMODELCASES The same writer shapes on the time model's schema (did-schema
%   #306, step 3; did2.unittest.helpers.timeModelSchema): nothing
%   quarantines; a converted document writes no time of today's classes and
%   at least one `time_reference` or inline time; its round trip (through
%   did2.convert.roundtrip.timeReferenceView) reports exactly its known
%   findings and nothing invented or unplaced. Whether a document is carried
%   is printed, not asserted: the time model carries what it does not decide
%   ([Babu treatment times wait for the Babu import]).
did2.unittest.helpers.timeModelSchema(testCase);
for k = 1:size(cases, 1)
    [label, v1] = cases{k, 1:2};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, [label ': quarantined on the time model''s schema']);
    if ~isempty(out.quarantine)
        for q = 1:numel(out.quarantine)
            fprintf('  %s: QUARANTINED [%s] %s\n', label, out.quarantine(q).identifier, ...
                out.quarantine(q).reason);
        end
        continue;
    end
    r = did2.convert.roundtrip.check(v1, out.migrated);
    fprintf('  time model: %s -> carried %d, %d document(s)\n', label, r.carried, numel(out.migrated));
    if r.carried
        continue;
    end
    classes = cellfun(@(d) d.className(), out.migrated, 'UniformOutput', false);
    verifyFalse(testCase, any(ismember(classes, {'relative_time_reference', ...
        'absolute_time_reference'})), [label ': today''s time class written on the time model''s schema']);
    inline = false;
    for d = 1:numel(out.migrated)
        b = out.migrated{d}.toStruct();
        inline = inline || isfield(did2.document.blockOf(b, 'interaction'), 'time_reference');
    end
    verifyTrue(testCase, any(strcmp(classes, 'time_reference')) || inline, ...
        [label ': no time_reference and no inline time']);
    lost = reshape(sort({r.lost.path}), 1, []);
    verifyEqual(testCase, lost, findingsFor(label), ...
        sprintf('%s (time model): lost paths are not the listed findings; lost: %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, sprintf('%s (time model): invented: %s', label, strjoin(r.invented, ', ')));
    verifyEmpty(testCase, r.unplaced, sprintf('%s (time model): unplaced: %s', label, strjoin(r.unplaced, '; ')));
end
end

function roundTripCases(testCase, cases)
for k = 1:size(cases, 1)
    [label, v1, carried] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, [label ': quarantined']);
    if ~isempty(out.quarantine)
        continue;
    end
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
    verifyEqual(testCase, r.carried, carried, [label ': carried?']);
    lost = reshape(sort({r.lost.path}), 1, []);
    verifyEqual(testCase, lost, findingsFor(label), ...
        sprintf('%s: lost paths are not the listed findings; lost: %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
    verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end
end

function s = describeLost(r)
parts = cell(1, numel(r.lost));
for k = 1:numel(r.lost)
    parts{k} = sprintf('%s (v1 %s, rebuilt %s)', r.lost(k).path, ...
        show(r.lost(k).v1), show(r.lost(k).rebuilt));
end
s = strjoin(parts, '; ');
if isempty(s); s = '(none)'; end
end

function s = show(v)
try
    s = jsonencode(v);
catch
    s = class(v);
end
end

function v1 = statesNoDuration(v1)
%STATESNODURATION The fixture as the time model's schema converts it.
%   [durations and text offsets carried as v1 until their import] (carry-192,
%   Jess Haley, 2026-12-02): on the time model's schema a treatment_drug that
%   states a duration is carried whole as v1. A test whose subject is not the
%   time (units, chemicals, locations) states no duration there, so its subject
%   is still converted and checked; the onset and offset (ISO date-times that
%   agree) stay.
v1.treatment_drug.administration_duration = [];
end

function verifyCarriedForItsDuration(testCase, v1)
%VERIFYCARRIEDFORITSDURATION On the time model's schema: V1 states a
%   duration, so it is carried whole as v1 under carry-192 ([durations and
%   text offsets carried as v1 until their import], Jess Haley, 2026-12-02).
%   Today's anchor end, duration and UTC normalisation have no time-model
%   shape (the time model stores no duration); the time model's conversion
%   of the drugs it decides is checked by testWriterShapesOnTheTimeModel and
%   testADrugWithoutADurationIsAReadingOnTheTimeModel.
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine, 'time model: quarantined');
verifyEqual(testCase, numel(out.passthrough), 1, 'time model: carried whole as v1 (carry-192)');
n = out.summary.migration_notes.carried_as_v1;
verifyTrue(testCase, startsWith(n.distinct_details{1}, '[carry-192] needs_mapping: a duration of '), ...
    n.distinct_details{1});
end

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function fx = writerFixtures()
fx = {vhlabHours(), muscimolAtV1(), groupLinked(), haleyOnset(), dabTarget(), ...
    birrenCno(), drugAtSite(), birrenVirus(), birrenVirusById(), virusAtV1(), ...
    babuTransfer(-72000), babuTransfer(NaN)};
end

function fx = didSideFixtures()
% the shapes testMigratorsJ / testFixtureCorpus use (snake `ontology_name`,
% the template's `location_ontologyNode`, `document_id` edges)
t1 = didTreatment('tr_d1', 'EMPTY:0000199', ...
    'treatment: grating direction-of-motion visual stimulation', 6.5, '');
t2 = didTreatment('tr_d2', 'CHEBI:5613', 'haloperidol', 2.5, 'uberon:0002436');
t3 = didTreatment('tr_d3', 'CHEBI:7035', 'muscimol', [], 'uberon:0002436');
t4 = didTreatment('tr_d4', '', 'cold exposure', 4.0, '');
d1 = didDrug('td_d1', 'CHEBI:5613,haloperidol,5', 'uberon:0002436', 'primary visual cortex');
d2 = didDrug('td_d2', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg']), 'UBERON:0001179', 'peritoneal cavity');
d2.treatment_drug.administration_onset_time = '2024-06-01T09:15:00Z';
d3 = didDrug('td_d3', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIm:C0212364,clozapine N-oxide,1e-05,OM:MolarVolumeUnit,Molar']), 'NCIm:C0179246', 'bath');
v = struct();
v.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v.base = struct('id', 'vi_d1', 'session_id', 'sess_09', ...
    'name', 'vi', 'datestamp', '2024-06-01T12:00:00.000Z');
v.virus_injection = struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', 'dilution', 1000, ...
    'virusLocation_OntologyName', 'uberon:0002436', 'virusLocation_name', 'V1');
x = struct();
x.document_class = struct('class_name', 'treatment_transfer', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
x.depends_on = [ ...
    struct('name', 'recipient_id', 'document_id', 'rec_001'), ...
    struct('name', 'donor_id',     'document_id', 'don_002')];
x.base = struct('id', 'tt_d1', 'session_id', 'sess_09', ...
    'name', 'graft', 'datestamp', '2024-06-01T12:00:00.000Z');
x.treatment_transfer = struct('entity_ontologyNode', 'UBERON:0005291', ...
    'entity_name', 'embryonic tissue', 'method_name', 'transplantation');
fx = {t1, t2, t3, t4, d1, d2, d3, v, x};
end

function v1 = didTreatment(id, node, name, numeric, stringValue)
v1 = struct();
v1.document_class = struct('class_name', 'treatment', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', 'trt', 'datestamp', '2024-06-01T12:00:00.000Z');
t = struct('ontology_name', node, 'name', name);
if ~isempty(numeric); t.numeric_value = numeric; end
if ~isempty(stringValue); t.string_value = stringValue; end
v1.treatment = t;
end

function v1 = didDrug(id, mixture, locNode, locName)
v1 = struct();
v1.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', 'td', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.treatment_drug = struct('mixture_table', mixture, ...
    'location_ontologyNode', locNode, 'location_name', locName);
end

% ----- writer shapes ---------------------------------------------------

function v1 = vhlabHours()
% treatmentMaker.create_treatment_doc, +vhlab/treatmentTable.m row 1: the
% looked-up node and label, numeric_value the hours, string_value ""
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000001', ...
    struct('ontologyName', 'EMPTY:0000199', ...
    'name', 'treatment: grating direction-of-motion visual stimulation', ...
    'string_value', '', 'numeric_value', 6.5), {'subject_id', 'subj_1'});
end

function v1 = muscimolAtV1()
% treatmentMaker.create_treatment_doc with a ChEBI substance whose
% string_value is the site CURIE (the Dab "Target Location" idiom)
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000002', ...
    struct('ontologyName', 'CHEBI:7035', 'name', 'muscimol', ...
    'string_value', 'UBERON:0002436', 'numeric_value', 2.5), {'subject_id', 'subj_1'});
end

function v1 = groupLinked()
% table2treatment: the second treatment of a group links the first by
% `manipulation_id`
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000003', ...
    struct('ontologyName', 'EMPTY:0000199', ...
    'name', 'treatment: grating direction-of-motion visual stimulation', ...
    'numeric_value', 3, 'string_value', ''), ...
    {'subject_id', 'subj_1', 'manipulation_id', '41268b6f5c6a3d4e_7a00000000000001'});
end

function v1 = eyeNaturalOldId()
% 20211116: a natural left eye opening on the old id EMPTY:10000008 (now
% EMPTY:0000197), no number: the writer's NaN, which ndiDoc's JSON round
% writes as null (read back empty)
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000010', ...
    struct('ontologyName', 'EMPTY:10000008', 'name', 'natural left eye opening', ...
    'numeric_value', NaN, 'string_value', ''), {'subject_id', 'subj_1'});
end

function v1 = eyeNaturalNaN()
% the same document as the 20211116 corpus file holds it: the file writes
% the literal NaN ("numeric_value": NaN, 4126952931dce5ff_c0d0bcc6fef010f0),
% which reads back NaN, not empty
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000014', ...
    struct('ontologyName', 'EMPTY:10000008', 'name', 'natural left eye opening', ...
    'numeric_value', NaN, 'string_value', ''), {'subject_id', 'subj_1'});
v1.treatment.numeric_value = NaN;
end

function v1 = eyePremature()
% Soph: a right eye opened prematurely, with the number 25 every one states
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000012', ...
    struct('ontologyName', 'EMPTY:0000196', ...
    'name', 'treatment: right eye premature eye opening', ...
    'numeric_value', 25, 'string_value', ''), {'subject_id', 'subj_1'});
end

function v1 = eyeNaturalGrouped()
% 20211116: a natural right eye opening that table2treatment linked to its
% group's first row (`manipulation_id`)
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000013', ...
    struct('ontologyName', 'EMPTY:10000009', 'name', 'natural right eye opening', ...
    'numeric_value', NaN, 'string_value', ''), ...
    {'subject_id', 'subj_1', 'manipulation_id', '41268b6f5c6a3d4e_7a00000000000011'});
end

function v1 = haleyOnset()
% +haley/doImport: food restriction onset, numeric_value [], the time as text
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000004', ...
    struct('ontologyName', 'EMPTY:0000202', ...
    'name', 'treatment: food restriction onset time', ...
    'numeric_value', [], 'string_value', '2024-05-01T08:00:00'), {'subject_id', 'worm_1'});
end

function v1 = dabTarget()
% +dabrowska/doImport: the optogenetic target location
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000005', ...
    struct('ontologyName', 'EMPTY:0000074', ...
    'name', 'Optogenetic Tetanus Stimulation Target Location', ...
    'numeric_value', [], 'string_value', 'UBERON:0001880'), {'subject_id', 'rat_1'});
end

function v1 = birrenCno()
% treatmentMaker.create_treatment_drug_doc, +birren/TreatmentCreator.m
% Chronic_48h_Dreads: the bath, a writetablechar mixture, onset/offset as
% 'yyyy-MM-ddTHH:mm:ss', duration in days
mix = sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIm:C0212364,clozapine N-oxide,1e-05,OM:MolarVolumeUnit,Molar\n']);
v1 = ndiDoc('treatment_drug', '41268b6f5c6a3d4e_7b00000000000001', ...
    struct('location_ontologyName', 'NCIm:C0179246', 'location_name', 'bath', ...
    'mixture_table', mix, 'administration_onset_time', '2024-05-30T00:00:00', ...
    'administration_offset_time', '2024-06-01T00:00:00', 'administration_duration', 2), ...
    {'subject_id', 'culture_1'});
end

function v1 = drugAtSite()
% treatmentMaker.create_treatment_drug_doc at an UBERON site
mix = sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg\n']);
v1 = ndiDoc('treatment_drug', '41268b6f5c6a3d4e_7b00000000000002', ...
    struct('location_ontologyName', 'UBERON:0001179', 'location_name', 'peritoneal cavity', ...
    'mixture_table', mix, 'administration_onset_time', '2024-06-01T09:15:00', ...
    'administration_offset_time', '2024-06-01T09:16:00', 'administration_duration', 1/1440), ...
    {'subject_id', 'rat_1'});
end

function v1 = birrenVirus()
% treatmentMaker.create_virus_injection_doc, +birren/TreatmentCreator.m
% neuronal_dreadds: the bath, no date, PND "3" (double() of the string),
% dilution 0, water as the diluent
v1 = ndiDoc('virus_injection', '41268b6f5c6a3d4e_7c00000000000001', ...
    struct('virus_OntologyName', 'AddGene:AAV9-hSyn-hM3D(Gq)-mCherry', ...
    'virus_name', 'AAV9-hSyn-hM3D(Gq)-mCherry', ...
    'virusLocation_OntologyName', 'NCIm:C0179246', 'virusLocation_name', 'bath', ...
    'virus_AdministrationDate', '', 'virus_AdministrationPND', 3, 'dilution', 0, ...
    'diluent_OntologyName', 'NCIm:C0043047', 'diluent_name', 'Water'), ...
    {'subject_id', 'culture_1'});
end

function v1 = birrenVirusById()
% birrenVirus with the Addgene number Birren's dataset map gives its construct
% name ([Birren construct name carried for mapping]), so generic migration
% converts it, and its diluent under the registered water, CHEBI:15377
% (Birren writes NCIm:C0043047, which no registry row holds, so the armed
% term check would refuse it)
v1 = birrenVirus();
v1.virus_injection.virus_OntologyName = 'addgene:50474';
v1.virus_injection.diluent_OntologyName = 'CHEBI:15377';
end

function v1 = virusAtV1()
% treatmentMaker.create_virus_injection_doc at a brain site, a dilution, a date
v1 = ndiDoc('virus_injection', '41268b6f5c6a3d4e_7c00000000000002', ...
    struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', ...
    'virusLocation_OntologyName', 'UBERON:0002436', 'virusLocation_name', 'V1', ...
    'virus_AdministrationDate', '2024-05-02', 'virus_AdministrationPND', 21, ...
    'dilution', 1000, 'diluent_OntologyName', '', 'diluent_name', ''), ...
    {'subject_id', 'mouse_1'});
end

function v1 = babuTransfer(timestamp)
% treatmentMaker.create_treatment_transfer_doc from +babu/TreatmentCreator.m:
% timestamp seconds(hours(-TransferTime)) (NaN where none was recorded) on
% dev_local_time; the agar plate entity; the pick method; donor_id set
v1 = ndiDoc('treatment_transfer', sprintf('41268b6f5c6a3d4e_7d0000000000000%d', 1 + isnan(timestamp)), ...
    struct('timestamp', timestamp, 'clocktype', 'dev_local_time', ...
    'entity_name', 'agar plate medium', 'entity_ontologyNode', 'MICRO:0000480', ...
    'method_name', 'C. elegans transfer method: titanium pick', ...
    'method_ontologyNode', 'EMPTY:0000256'), ...
    {'recipient_id', 'worm_1', 'donor_id', 'plate_1'});
end

function v1 = ndiDoc(className, id, block, deps)
% ndi.document(className) from its template (+ base.json), as
% S.newdocument(className, className, block) writes it: base.session_id set,
% base.name left '', the class block REPLACED by the writer's struct, the
% template's depends_on entries kept and DEPS ({name, value, ...}) set in place
% (set_dependency_value); then the JSON round a corpus file goes through
tpl = loadTemplate(className);
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.depends_on = tpl.depends_on;
for k = 1:2:numel(deps)
    hit = find(strcmp({v1.depends_on.name}, deps{k}), 1);
    v1.depends_on(hit).value = deps{k + 1};
end
if isfield(tpl, 'files')
    v1.files = tpl.files;
end
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.(className) = block;
v1 = jsondecode(jsonencode(v1));
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end
