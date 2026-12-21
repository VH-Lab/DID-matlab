function tests = testFinalCarryCensus
%TESTFINALCARRYCENSUS The final documents carried as v1, by class and carry row.
%
%   did2.convert.finalCarryCensus counts the documents a run writes that are
%   carried as v1 IN THE END, from the run's migration report (did-schema
%   corpus round 2026-12-21: Dab's stimulus_baths are carried after pass 1,
%   carry-206's entities by the last pass, and a note can outlive the
%   document it was left on). did-schema tools/bar2_gap.py reads the census
%   from the corpus report's `final_v1`.
%
%   Run with:  results = runtests('did2.unittest.testFinalCarryCensus');

tests = functiontests(localfunctions);
end

function setup(testCase) %#ok<INUSD>
did2.convert.migrationReport('begin');
end

function teardown(testCase) %#ok<INUSD>
did2.convert.migrationReport('end');
end

function testEveryFinalV1DocumentIsCountedByClassAndRow(testCase)
did2.convert.migrationReport('carried', 'bath_1', 'stimulus_bath', 'carry-157', 'no epoch time');
did2.convert.migrationReport('carried', 'bath_2', 'stimulus_bath', 'carry-155', 'osm');
did2.convert.migrationReport('carried', 'probe_1', 'probe', 'carry-206', 'unnamed');
% a dependent carried with its unit: counted under the unit's row only
did2.convert.migrationReport('carried', 'ee_1', 'element_epoch', ...
    'carry-064 carry-062', 'its element is carried');
% a note left on a document the run does not write is not counted
did2.convert.migrationReport('carried', 'gone_1', 'syncrule_mapping', 'carry-036', 'dropped later');
docs = {v1('bath_1', 'stimulus_bath'), v1('bath_2', 'stimulus_bath'), ...
    v1('probe_1', 'probe'), v1('ee_1', 'element_epoch'), ...
    v1('plain_1', 'subject'), v2('x', 'entity')};
c = did2.convert.finalCarryCensus(docs);
verifyTrue(testCase, c.measured);
verifyEqual(testCase, c.documents, 6, 'the denominator is every document given');
verifyEqual(testCase, c.v1_stamped, 5, 'a v2 document is not carried');
verifyEqual(testCase, c.with_a_row, 4);
verifyEqual(testCase, c.with_no_row, 1, 'a v1 document no carry names');
got = containers.Map();
for k = 1:numel(c.class_rows)
    got([c.class_rows(k).class '|' c.class_rows(k).row]) = c.class_rows(k).count;
end
verifyEqual(testCase, sort(got.keys), sort({'stimulus_bath|carry-157', ...
    'stimulus_bath|carry-155', 'probe|carry-206', 'element_epoch|carry-062', 'subject|'}));
verifyEqual(testCase, sum(cell2mat(got.values)), c.v1_stamped, ...
    'each carried document is counted once when it cites one row');
verifyFalse(testCase, isKey(got, 'syncrule_mapping|carry-036'), ...
    'a carry of a document not written is not in the census');
verifyEqual(testCase, c.register_rows, {'carry-062', 'carry-064', 'carry-155', ...
    'carry-157', 'carry-206'});
verifyEqual(testCase, c.register_row_counts, [1 1 1 1 1]);
verifyEqual(testCase, sum([c.class_counts.count]), c.v1_stamped, ...
    'class_counts count each carried document once');
end

function testADocumentWithTwoCarryNotesIsCountedOnce(testCase)
% did-schema corpus round 2026-12-21 (DID-matlab run 50732876422): a
% document carrying two notes was counted once per row, so JH's 2078
% distance_metadata read 4156 and the class rows summed past v1_stamped.
% Two notes on one document, each citing its own row by tag:
did2.convert.migrationReport('carried', 'two_1', 'stimulus_bath', ...
    '[carry-155] unread unit', '[carry-155] unread unit');
did2.convert.migrationReport('carried', 'two_1', 'stimulus_bath', ...
    '[carry-180] unregistered term', '[carry-180] unregistered term');
did2.convert.migrationReport('carried', 'one_1', 'stimulus_bath', ...
    '[carry-155] unread unit', '[carry-155] unread unit');
c = did2.convert.finalCarryCensus({v1('two_1', 'stimulus_bath'), ...
    v1('one_1', 'stimulus_bath')});
verifyEqual(testCase, c.v1_stamped, 2, 'two documents, whatever their notes');
verifyEqual(testCase, c.with_a_row, 2);
verifyEqual(testCase, numel(c.class_counts), 1);
verifyEqual(testCase, c.class_counts(1).class, 'stimulus_bath');
verifyEqual(testCase, c.class_counts(1).count, 2, ...
    'the document with two notes is counted once under its class');
verifyEqual(testCase, sum([c.class_counts.count]), c.v1_stamped, ...
    'class_counts sum to the documents');
got = containers.Map();
for k = 1:numel(c.class_rows)
    got(c.class_rows(k).row) = c.class_rows(k).count;
end
verifyEqual(testCase, got('carry-155'), 2, 'each row still lists its documents');
verifyEqual(testCase, got('carry-180'), 1);
verifyEqual(testCase, c.register_row_counts, [2 1]);
end

function testARowNamedInAReasonIsNotCited(testCase)
% JH's distance_metadata note cites carry-147 by tag and names carry-063 in
% its prose (the distance element's row): it cites carry-147 only, as
% did2.convert.reportNote counts it.
note = ['[carry-147] needs_mapping: built where the dataset map names the ' ...
    'distance element (carry-063) ([distance and its metadata are one statement])'];
% as did2.convert.reportNote('carried_as_v1', ...) records it: the detail is
% both the carry and the reason
did2.convert.migrationReport('carried', 'dm_1', 'distance_metadata', note, note);
did2.convert.migrationReport('carried', 'el_1', 'element', ...
    '[carry-063] needs_mapping: a position element', ...
    '[carry-063] needs_mapping: a position element');
c = did2.convert.finalCarryCensus({v1('dm_1', 'distance_metadata'), ...
    v1('el_1', 'element')});
verifyEqual(testCase, c.v1_stamped, 2);
verifyEqual(testCase, numel(c.class_rows), 2, 'one row per document');
for k = 1:numel(c.class_rows)
    if strcmp(c.class_rows(k).class, 'distance_metadata')
        verifyEqual(testCase, c.class_rows(k).row, 'carry-147');
    end
end
verifyEqual(testCase, sum([c.class_rows.count]), c.v1_stamped);
verifyEqual(testCase, c.register_rows, {'carry-063', 'carry-147'});
verifyEqual(testCase, c.register_row_counts, [1 1], ...
    'carry-063 is cited by the element only');
end

function testWithNoRunHeldTheCensusIsNotMeasured(testCase)
did2.convert.migrationReport('end');
c = did2.convert.finalCarryCensus({v1('a', 'subject')});
verifyFalse(testCase, c.measured);
verifyEqual(testCase, c.documents, 1);
verifyEqual(testCase, c.v1_stamped, 0, 'not measured, and said so by .measured');
verifyEmpty(testCase, c.class_rows);
verifyEmpty(testCase, c.class_counts);
end

function d = v2(id, cls)
d = struct('document_class', struct('class_name', cls, ...
    'schema_version', did2.schema.v2Stamp()), 'base', struct('id', id));
end

function d = v1(id, cls)
d = struct('document_class', struct('class_name', cls, ...
    'schema_version', 'did_v1'), 'base', struct('id', id));
end
