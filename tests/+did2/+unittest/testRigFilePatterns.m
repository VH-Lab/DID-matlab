function tests = testRigFilePatterns
%TESTRIGFILEPATTERNS v1 file patterns translated to v2 rig file patterns, and their check.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [file patterns are I-Regexp]: a rig's
%   file pattern is an I-Regexp (RFC 9485) with at most one pair of
%   parentheses, the stem; "Migration translates v1's `#` into `(.+)`, `\d`
%   into `[0-9]`, and drops `\>`".
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: a pattern is
%   matched against the file's path relative to the session folder; "Files
%   whose captured stems are equal form one epoch"; the corpus check "must
%   show each translated rig selects v1's files and v1's epochs".
%
%   The translations asserted here are every v1 pattern of the B, Dab,
%   20211116, Soph and PRED corpora's filenavigator documents (corpus census,
%   2026-12-11). did-schema's tools/file_pattern_vectors.json holds the same
%   translated patterns for its gate (tools/check_file_patterns.py).
tests = functiontests(localfunctions);
end

function testEveryCorpusPatternTranslates(testCase)
cases = {
    'reference.txt',                          'ndi.file.navigator.epochdir',    '([^/]+)/reference\.txt'
    '.*\.rhd\>',                              'ndi.file.navigator.epochdir',    '([^/]+)/[^/]*\.rhd'
    'vhintan_channelgrouping.txt',            'ndi.file.navigator.epochdir',    '([^/]+)/vhintan_channelgrouping\.txt'
    'vhintan_intan2spike2time.txt',           'ndi.file.navigator.epochdir',    '([^/]+)/vhintan_intan2spike2time\.txt'
    '.*\.smr\>',                              'ndi.file.navigator.epochdir',    '([^/]+)/[^/]*\.smr'
    'vhspike2_channelgrouping.txt',           'ndi.file.navigator.epochdir',    '([^/]+)/vhspike2_channelgrouping\.txt'
    'stimtimes.txt',                          'ndi.file.navigator.epochdir',    '([^/]+)/stimtimes\.txt'
    'verticalblanking.txt',                   'ndi.file.navigator.epochdir',    '([^/]+)/verticalblanking\.txt'
    'stims.mat',                              'ndi.file.navigator.epochdir',    '([^/]+)/stims\.mat'
    'spike2data.smr',                         'ndi.file.navigator.epochdir',    '([^/]+)/spike2data\.smr'
    '#\.mat\>',                               'ndi.file.navigator',             '(.+)\.mat'
    '#\.epochprobemap.txt\>',                 'ndi.file.navigator',             '(.+)\.epochprobemap\.txt'
    '#_\d{6}_\d{6}\.rhd\>',                   'ndi.file.navigator.rhd_series',  '([^/]+)_[0-9]{6}_[0-9]{6}\.rhd'
    '#_\d{6}_\d{6}\._epochprobemap\.txt\>',   'ndi.file.navigator.rhd_series',  '([^/]+)_[0-9]{6}_[0-9]{6}\._epochprobemap\.txt'
    };
for k = 1:size(cases, 1)
    [p, ok, why] = did2.convert.rigfiles.translate(cases{k, 1}, cases{k, 2});
    verifyTrue(testCase, ok, sprintf('%s: %s', cases{k, 1}, why));
    verifyEqual(testCase, p, cases{k, 3}, cases{k, 1});
    verifyTrue(testCase, did2.convert.rigfiles.isPattern(p), p);
end
end

function testAnchorsAndProbeMapGroupsAreDropped(testCase)
verifyEqual(testCase, did2.convert.rigfiles.translate('^epochprobemap\.txt$', 'ndi.file.navigator.epochdir'), ...
    '([^/]+)/epochprobemap\.txt');
verifyEqual(testCase, did2.convert.rigfiles.translate('(.*)epochprobemap.txt', 'ndi.file.navigator.epochdir'), ...
    '([^/]+)/[^/]*epochprobemap\.txt');
end

function testTranslationsKeepV1DepthAndScope(testCase)
% v1 matched base names, in the folders its navigator searched; a
% translated pattern must select no other file ([one defined file pattern
% syntax]).
p = did2.convert.rigfiles.translate('.*\.rhd\>', 'ndi.file.navigator.epochdir');
verifyFalse(testCase, did2.convert.rigfiles.fullMatch('t1/sub/x.rhd', p), 'epochdir searches one folder level');
verifyTrue(testCase, did2.convert.rigfiles.fullMatch('t1/x.rhd', p));
p = did2.convert.rigfiles.translate('#_\d{6}_\d{6}\.rhd\>', 'ndi.file.navigator.rhd_series');
verifyFalse(testCase, did2.convert.rigfiles.fullMatch('sub/r_101010_101010.rhd', p), 'rhd_series reads the session folder only');
p = did2.convert.rigfiles.translate('#\.mat\>', 'ndi.file.navigator');
[tf, stem] = did2.convert.rigfiles.fullMatch('a/b/x.mat', p);
verifyTrue(testCase, tf, 'the base navigator searches every depth');
verifyEqual(testCase, stem, 'a/b/x');
verifyEqual(testCase, did2.convert.rigfiles.translate('[^_]x\#', 'ndi.file.navigator.epochdir'), ...
    '([^/]+)/[^/_]x#', 'a negated class never admits /; an escaped # is literal');
end

function testUntranslatablePatternsSayWhy(testCase)
cases = {
    'a\wb.txt',            'ndi.file.navigator.epochdir'     % \w
    '#.a#.b',              'ndi.file.navigator'              % two stems
    '#.nev',               'ndi.file.navigator.epochdir'     % folder and # stems
    'reference.txt',       'ndi.file.navigator'              % base navigator without #
    '(a|b).txt',           'ndi.file.navigator.epochdir'     % a group that is not (.*)
    '#\.bin\>',            'ndi.file.navigator.vhlab_np_epochdir'  % navigator with no rule
    'a\<b',                'ndi.file.navigator.epochdir'
    };
for k = 1:size(cases, 1)
    [p, ok, why] = did2.convert.rigfiles.translate(cases{k, 1}, cases{k, 2});
    verifyFalse(testCase, ok, cases{k, 1});
    verifyEmpty(testCase, p);
    verifyNotEmpty(testCase, why);
end
end

function testValidatorRefusesWhatIRegexpOrTheReadersRefuse(testCase)
bad = {'(.+)/(.+)\.rhd', '(?:a)', '#_\d{6}', '.*\.rhd\>', '^a$', 'a\p{L}', 'a{3,1}', ...
    'a)', '(a', '[a', '[z-a]', '*a', 'a{', 'a\'};
for k = 1:numel(bad)
    [ok, why] = did2.convert.rigfiles.isPattern(bad{k});
    verifyFalse(testCase, ok, bad{k});
    verifyNotEmpty(testCase, why, bad{k});
end
good = {'([^/]+)/reference\.txt', '[#]x|a{2,3}[^_\]-]', '\^literal[$]', 'reference\.txt'};
for k = 1:numel(good)
    [ok, why] = did2.convert.rigfiles.isPattern(good{k});
    verifyTrue(testCase, ok, [good{k} ': ' why]);
end
end

function testEqualStemsFormEpochsAndHiddenFoldersAreSkipped(testCase)
P = {'([^/]+)/reference\.txt', '([^/]+)/.*\.rhd', '([^/]+)/vhintan_channelgrouping\.txt'};
L = {'.ndi/reference.txt', 't1/reference.txt', 't1/b.rhd', 't1/a.rhd', ...
    't1/vhintan_channelgrouping.txt', 't2/reference.txt', 't2/vhintan_channelgrouping.txt', ...
    't3/._c.rhd', 't3/reference.txt', 't3/c.rhd', 't3/vhintan_channelgrouping.txt'};
E = did2.convert.rigfiles.stemGroups(L, P);
verifyEqual(testCase, {E.stem}, {'t1', 't3'}, ...
    't2 lacks an .rhd file, so it is no epoch; .ndi is hidden (did-schema #414)');
verifyEqual(testCase, E(1).files', {'t1/a.rhd', 't1/b.rhd', 't1/reference.txt', ...
    't1/vhintan_channelgrouping.txt'}, 'ordered by path name');
verifyEqual(testCase, E(1).kinds', {2, 2, 1, 3});
verifyEqual(testCase, E(2).files', {'t3/c.rhd', 't3/reference.txt', 't3/vhintan_channelgrouping.txt'});
end

function testCorpusCheckFindsV1EpochsFromIngestedFiles(testCase)
root = '/data/2008-05-22/';
docs = {};
docs{end+1} = navigatorDoc('nav1', 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''stimtimes.txt'', ''stims.mat'' }', '{ ''stimtimes.txt'' }');
docs{end+1} = rigDoc('rig1', 'vhvis_spike2', 'nav1', 'mdr1');
docs{end+1} = struct('document_class', struct('class_name', 'daqmetadatareader'), ...
    'base', struct('id', 'mdr1', 'name', ''), ...
    'daqmetadatareader', struct('tab_separated_file_parameter', 'stims.mat'));
for t = {'t00001', 't00002'}
    docs{end+1} = ingestedDoc('nav1', t{1}, ...
        {['epochid://' t{1}], [root t{1} '/reference.txt'], [root t{1} '/stimtimes.txt'], ...
         [root t{1} '/stims.mat']}); %#ok<AGROW>
end
rows = did2.convert.rigfiles.corpusCheck(docs);
verifyNumElements(testCase, rows, 1);
verifyEqual(testCase, rows.status, 'equal');
verifyEqual(testCase, rows.ingested_epochs, 2);
verifyEqual(testCase, rows.equal_epochs, 2);
verifyEqual(testCase, rows.unique_probe_map_kind, 2, 'stimtimes.txt is v1''s probe-map file');
verifyEqual(testCase, rows.unique_metadata_kind, 3, 'stims.mat is the metadata reader''s file');
verifyEqual(testCase, rows.reordered_epochs, 2, 'stims.mat sorts before stimtimes.txt');

% a v1 epoch the translated patterns cannot form is reported, not passed
docs{end+1} = ingestedDoc('nav1', 't00003', {[root 't00003/reference.txt'], [root 't00003/stims.mat']});
rows = did2.convert.rigfiles.corpusCheck(docs);
verifyEqual(testCase, rows.status, 'different');
verifyNumElements(testCase, rows.v1_only, 1);
end

function testANavigatorWithNoIngestedEpochIsNotMeasured(testCase)
docs = {navigatorDoc('nav1', 'ndi.file.navigator.epochdir', '{ ''reference.txt'', ''.*\.rhd\>'' }', '')};
rows = did2.convert.rigfiles.corpusCheck(docs);
verifyEqual(testCase, rows.status, 'not measured');
verifyEqual(testCase, rows.ingested_epochs, 0);
end

function testARhdSeriesEpochIsAcceptedWhenV1sFileIsFirst(testCase)
% [PRED rigs settled] (4) (did-schema did_v2_go_forward_class_audit.md,
% Jess Haley, 2026-12-11): v1 lists only the earliest file of a series; v2
% lists every file, and the check accepts the epoch when v1's file is the
% first of v2's list
root = '/data/pred1/';
docs = {navigatorDoc('nav1', 'ndi.file.navigator.rhd_series', ...
    '{ ''#_\d{6}_\d{6}\.rhd\>'', ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }', ...
    '{ ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }')};
docs{end+1} = ingestedDoc('nav1', 'r1', {[root 'r1_101010_101010.rhd'], ...
    [root 'r1_101010_101010._epochprobemap.txt']});
M = containers.Map({'nav1'}, {{'r1_101010_101010.rhd', 'r1_101010_102010.rhd', ...
    'r1_101010_101010._epochprobemap.txt'}});
rows = did2.convert.rigfiles.corpusCheck(docs, 'Listings', M);
verifyEqual(testCase, rows.status, 'equal');
verifyEqual(testCase, rows.equal_epochs, 1);
verifyEmpty(testCase, rows.v2_only);

% v1's file is not the first of its kind: not accepted
docs{2} = ingestedDoc('nav1', 'r1', {[root 'r1_101010_102010.rhd'], ...
    [root 'r1_101010_101010._epochprobemap.txt']});
rows = did2.convert.rigfiles.corpusCheck(docs, 'Listings', M);
verifyEqual(testCase, rows.status, 'different');
verifyEqual(testCase, rows.equal_epochs, 0);
end

function d = navigatorDoc(id, cls, fp, mapFp)
d = struct('document_class', struct('class_name', 'filenavigator'), ...
    'base', struct('id', id, 'name', ''), ...
    'filenavigator', struct('ndi_filenavigator_class', cls, 'fileparameters', fp, ...
        'epochprobemap_class', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', ...
        'epochprobemap_fileparameters', mapFp));
end

function d = rigDoc(id, name, navId, mdrId)
d = struct('document_class', struct('class_name', 'daqsystem'), ...
    'base', struct('id', id, 'name', name), ...
    'depends_on', struct('name', {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id', 'daqmetadatareader_id_1'}, ...
        'value', {navId, 'r1', '', mdrId}));
end

function d = ingestedDoc(navId, epochId, files)
d = struct('document_class', struct('class_name', 'epochfiles_ingested'), ...
    'base', struct('id', ['e_' epochId], 'name', ''), ...
    'depends_on', struct('name', 'filenavigator_id', 'value', navId), ...
    'epochfiles_ingested', struct('epoch_id', epochId, 'files', {files}));
end
