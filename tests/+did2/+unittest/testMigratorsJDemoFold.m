function tests = testMigratorsJDemoFold
%TESTMIGRATORSJDEMOFOLD The demo migrators: v1 demoNDI and demoNDIMock stay v1.
%
%   INVERTED 2026-12-12. Decided by Jess Haley, 2026-12-11 [demo class
%   retires; v1 demo deferred] (did-schema docs/plans/
%   did_v2_go_forward_class_audit.md): "the v2 `demo` class retires; a v1
%   `demoNDI` or `demoNDIMock` document has no v2 home yet under [corpora
%   first], stays readable as v1 and is reported by id as deferred". The fold
%   tests below asserted the 3 -> 1 fold into `demo`; they now assert each
%   document is carried whole, citing carry-210 / carry-211 (awaiting_home),
%   and listed by id in the migration report. The rest of this header is the
%   fold's history.
%
%   WAS: The 3 -> 1 demo collapse, TargetVersion 'V_eta'.
%
%     did_v1 demoNDI      -> demo, is_mock FALSE
%     did_v1 demoNDIMock  -> demo, is_mock TRUE   (value inherited from demoNDI)
%     did_v1 mock         -> NO MIGRATOR: no document can carry it alone
%
%   Signed by the team 2026-08-06 and recorded at did-schema
%   `tools/build_v_eta.py:1817-1867` (deleted 2026-10-21), which builds `stable/demo.json` and DELETES
%   `demo_ndi`, `demo_ndi_mock` and `mock` from the built set. The migrator half
%   did not exist until now, so a real document passed through to a class name
%   with no schema.
%
%   ---------------------------------------------------------------------
%   THE FIXTURES ARE did_v1 SHAPED, IN NDI's OWN camelCase
%   ---------------------------------------------------------------------
%   Deliberately: they are driven through the whole pipeline
%   (did2.convert.v1_to_v2), so universalRenames performs the class-name and
%   block-key rename before the migrator is dispatched. That rename is the part
%   this repository has already got wrong once -- `demo_ndi` was dispositioned
%   DELETE on 2026-08-06 on the evidence "absent from NDI origin/main; referenced
%   by NOTHING", from a grep for a string NDI has never contained -- so testing
%   the camelCase side of it is the point, not an incidental detail.
%
%   Every field name and value below is the WRITER's:
%
%     +ndi/+calc/+example/simple.m:105-113   demoNDIMock carrying a demoNDI block
%                                            with value 5, plus filename1.ext
%     +ndi/+calc/+example/simple.m:125-126   the same with value 10
%     +ndi/+test/+database/test_ndi_document.m:33-35   a plain demoNDI, value 5
%     ndi_common/database_documents/mock.json          mock: { ismock: 1 }
%     ndi_common/database_documents/demoNDI.json       demoNDI: { value: "" },
%                                                      files: [ filename1.ext ]
%
%   The three property blocks on the mock fixture are not invented either: NDI
%   materialises superclass blocks into the body
%   (`+ndi/document.m:1063-1100`, readblankdefinition step 3).
%
%   UNVERIFIED: there is no MATLAB in the authoring environment, so none of these
%   tests has been executed. They are written from the code as it stands and from
%   the writer evidence quoted above.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJDemoFold');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% The migrators run inside did2.convert.v1_to_v2, which disarms the
% TermRegistry strict mode for the call (T19: the check is for imports; a
% migrator transcribes the source's own terms, which the registry need not
% hold yet). A test that calls a migrator directly runs it the same way.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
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

function msg = reasonsOf(out)
%REASONSOF The quarantine reasons, as a NON-EMPTY diagnostic.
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

% ===================== fixtures, built from the writer ======================

function v1 = demoNdiV1(value)
%DEMONDIV1 A did_v1 `demoNDI` as +ndi/+test/+database/test_ndi_document.m:33
%   writes one: one property block with `value`, no dependencies, and the
%   filename1.ext the template's file_list declares.
v1 = struct();
v1.document_class = struct('class_name', 'demoNDI', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
v1.base = struct('id', 'demo_1', 'session_id', 'sess_09', ...
    'name', 'doc_1', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.demoNDI = struct('value', value);
v1.files = struct('file_list', {{'filename1.ext'}});
end

function v1 = demoNdiMockV1(value, ismock)
%DEMONDIMOCKV1 A did_v1 `demoNDIMock` as ndi.calc.example.simple writes one.
%   THREE property blocks, because demoNDIMock subclasses BOTH mock and demoNDI
%   and NDI materialises superclass blocks into the body: its own (empty -- the
%   class declares no fields), `mock` (ismock) and `demoNDI` (value).
v1 = struct();
v1.document_class = struct('class_name', 'demoNDIMock', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'mock', 'class_version', '1.0.0'), ...
                      struct('class_name', 'demoNDI', 'class_version', '1.0.0') ]);
v1.base = struct('id', 'demo_mock_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.demoNDIMock = struct();
v1.mock = struct('ismock', ismock);
v1.demoNDI = struct('value', value);
v1.files = struct('file_list', {{'filename1.ext'}});
end

% ===================== carried, reported as deferred ========================

function testDemoNdiIsCarriedAsDeferred(testCase)
% INVERTED from testDemoNdiFoldsToDemoWithIsMockFalse ([demo class retires; v1
% demo deferred]): no `demo` is written; the v1 document is carried whole, id
% preserved, citing carry-210
verifyCarriedDeferred(testCase, demoNdiV1(5), 'carry-210');
end

function testDemoNdiMockIsCarriedAsDeferred(testCase)
% INVERTED from testDemoNdiMockFoldsToDemoWithTheInheritedValue and
% testDemoMockReadsAStoredIsMockRatherThanAssumingIt: all three v1 blocks stay
% as v1 wrote them, citing carry-211
verifyCarriedDeferred(testCase, demoNdiMockV1(10, 1), 'carry-211');
verifyCarriedDeferred(testCase, demoNdiMockV1(3, 0), 'carry-211');
end

function testTheReportListsThemByIdAsDeferred(testCase)
% [corpora first]: "its documents stay readable in v1 and the run reports
% them"; the migration report lists each by id, why 'waits for its v2 home'
% (awaiting_home), with the documents it read as the denominator
out = runJ({demoNdiV1(5), demoNdiMockV1(10, 1)});
rep = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, rep.counts.documents, 2, 'the denominator');
verifyEqual(testCase, rep.counts.not_migrated, 2);
verifyEqual(testCase, sort({rep.not_migrated.document_id}), {'demo_1', 'demo_mock_1'});
verifyEqual(testCase, unique({rep.not_migrated.why}), {'waits for its v2 home'});
verifyTrue(testCase, all(contains({rep.not_migrated.reason}, '[demo class retires; v1 demo deferred]')));
end

% ===================== the value guard =====================================

function testAnUnsetValueIsCarriedAsWritten(testCase)
% INVERTED from testDemoUnsetValueIsOmittedNeverInvented: nothing is
% converted, so nothing can be invented; the template's empty value is kept
% exactly as v1 wrote it
verifyCarriedDeferred(testCase, demoNdiV1(''), 'carry-210');
end

function testAValueNoV2FieldCouldHoldIsCarriedNotQuarantined(testCase)
% INVERTED from testDemoRefusesAValueItCannotHold, which asserted the fold
% quarantined a text value (did2:convert:demoUnmappableValue): with no v2
% `demo` there is no field to refuse it, so the document is carried as
% deferred like any other
verifyCarriedDeferred(testCase, demoNdiV1('a string nobody declared'), 'carry-210');
end

function testDemoRefusesAFieldItHasNoDestinationFor(testCase)
% Read raw (did2.convert.rawV1Classes), a field outside NDI's template carries
% the document whole as v1 ([fields outside the template are malformed],
% carry-100, Jess Haley, 2026-10-27), named in the note; that check runs before
% the deferred carry, so such a document is reported malformed
v1 = demoNdiV1(5);
v1.demoNDI.somethingNew = 'x';
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
d = strjoin(cellstr(out.summary.migration_notes.carried_as_v1.distinct_details), ' | ');
verifyTrue(testCase, contains(d, '[carry-100]') && contains(d, 'demoNDI.somethingNew'), d);
verifyFalse(testCase, contains(d, '[carry-210]'), d);
end

% ===================== under the validator =================================

function testTheCarriedDemoDocumentsValidate(testCase)
% INVERTED from testDemoFoldValidatesUnderVEta: with validation on, both
% carried documents pass (a carried v1 document is checked as v1), and none
% is quarantined
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the demo carry validation test');
for v1 = {demoNdiV1(5), demoNdiMockV1(10, 1)}
    out = runJValidated(v1{1});
    verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
    assertEqual(testCase, numel(out.migrated), 1);
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
end
end

function verifyCarriedDeferred(testCase, v1, row)
% V1 is carried as its untouched v1 source, citing ROW as awaiting_home (V1
% in the shape a corpus delivers, so a carry compares equal to its source)
v1 = jsondecode(jsonencode(v1));
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
label = sprintf('%s %s', v1.document_class.class_name, v1.base.id);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, contains(notes, ['[' row '] awaiting_home: ']), sprintf('%s: %s', label, notes));
verifyTrue(testCase, contains(notes, '[demo class retires; v1 demo deferred]'), notes);
for k = 1:numel(out.migrated)
    verifyNotEqual(testCase, did2.unittest.helpers.classKey(out.migrated{k}), 'demo', ...
        [label ': a v2 demo was written']);
end
end

% ===================== `mock` needs no migrator ============================

function testBareMockHasNoMigratorBecauseNoDocumentCanCarryIt(testCase)
% A DURABLE FACT, and the reason a file is ABSENT -- which nothing else in this
% repository can record, because an absence leaves no code to read.
%
% `mock` is a superclass. It is deleted from the built V_eta set alongside the
% other two, so a bare `mock` document would pass through and quarantine. None
% can exist: across 1002 .m files on NDI origin/main, `ndi.document('mock'`,
% `newdocument('mock'` and `'isa','mock'` return 0 hits between them, and the
% token `ismock` returns 0 in any case, while the quoted literal 'mock' returns
% 13 -- a subject-identifier substring, an email prefix, a path segment,
% epochfile names and openMINDS object names, none of them a document class. The
% zero is a measurement, not a property of the query.
%
% The two sibling lookups are asserted PRESENT in the same test, so this cannot
% degrade into a broken-lookup tautology that passes while checking nothing.
assertFalse(testCase, isempty(which('did2.convert.migrators_j.demo_ndi')), ...
    'the demo_ndi migrator does not resolve; the mock assertion below is meaningless');
assertFalse(testCase, isempty(which('did2.convert.migrators_j.demo_ndi_mock')), ...
    'the demo_ndi_mock migrator does not resolve; the mock assertion below is meaningless');
verifyTrue(testCase, isempty(which('did2.convert.migrators_j.mock')), ...
    ['a migrator was added for the bare `mock` class -- read demo_ndi_mock.m''s ' ...
     'header first: it is written for a class no NDI writer constructs']);
end
