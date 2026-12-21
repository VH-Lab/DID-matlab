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
end

function testWithNoRunHeldTheCensusIsNotMeasured(testCase)
did2.convert.migrationReport('end');
c = did2.convert.finalCarryCensus({v1('a', 'subject')});
verifyFalse(testCase, c.measured);
verifyEqual(testCase, c.documents, 1);
verifyEqual(testCase, c.v1_stamped, 0, 'not measured, and said so by .measured');
verifyEmpty(testCase, c.class_rows);
end

function d = v2(id, cls)
d = struct('document_class', struct('class_name', cls, ...
    'schema_version', did2.schema.v2Stamp()), 'base', struct('id', id));
end

function d = v1(id, cls)
d = struct('document_class', struct('class_name', cls, ...
    'schema_version', 'did_v1'), 'base', struct('id', id));
end
