function [term, found] = rigFileFormat(v1pattern, ndrReader)
%RIGFILEFORMAT The format term of one kind of a v1 rig's epoch files.
%
%   [TERM, FOUND] = did2.convert.rigFileFormat(V1PATTERN, NDRREADER) is the
%   {node, name} format term of the files a v1 navigator pattern V1PATTERN
%   selects, given the rig's NDR reader string NDRREADER ('' when the rig is
%   not read through NDR), and FOUND true; with no decided term, TERM is []
%   and FOUND false.
%
%   The rows are the file kinds of the B, Dab, 20211116 and Soph corpora's
%   rigs, with the terms decided in did-schema
%   did_v2_go_forward_class_audit.md (Decided by Jess Haley, 2026-12-11):
%     [Intan RHD format term]                   .rhd
%     [Spike2 files are the openMINDS content type]  .smr, spike2data.smr
%     [VH-Lab and NDI probe list formats]       reference.txt, *_channelgrouping.txt,
%                                               <stem>.epochprobemap.txt
%     [VH-Lab stimulus file formats]            stimtimes.txt, verticalblanking.txt,
%                                               stims.mat
%     [rig clock alignment shape] (1)           vhintan_intan2spike2time.txt
%     [image formats are the EDAM rows; Dab MAT layout] (2)  the Dab rig's
%                                               <stem>.mat (read by NDR 'dabrowska')
%     [PRED rigs settled] (1), (2)              PRED's rhd_series files: its
%                                               <stem>_<date>_<time>.rhd (read
%                                               by NDR 'intan', the same Intan
%                                               RHD format) and its
%                                               <stem>_<date>_<time>._epochprobemap.txt
%   Two rows are NDI's own example-session patterns, which no corpus holds
%   (NDI-matlab's Intan example session and the tests built from it):
%   `#.rhd`, the same Intan RHD files ([Intan RHD format term]: extension
%   and exact synonym "rhd"), and `#.epochprobemap.ndi`, a file read by
%   ndi.epoch.epochprobemap_daqsystem, as PRED's is ([PRED rigs settled]
%   (1)). Proposed (not decided): these two rows; under [corpora first] a
%   rig file kind outside the corpora would otherwise wait for its home.
%
%   The EMPTY nodes are those of empty-ontology PR #63 (branch
%   claude/terms-1211); "NewStim stimulus record MAT layout" is EMPTY:0000585
%   ([grating defined; stims.mat start; four parents] (2)).
%
%   See also did2.convert.rigFileKinds.

arguments
    v1pattern {mustBeTextScalar}
    ndrReader {mustBeTextScalar} = ''
end

spike2 = {'openminds:contentTypes/application_vnd.spike2.sonpy.son', 'application/vnd.spike2.sonpy.son'};
T = {
    'reference.txt',                   '',          {'EMPTY:0000550', 'VH-Lab reference list format'}
    '.*\.rhd\>',                       '',          {'EMPTY:0000549', 'Intan RHD format'}
    'vhintan_channelgrouping.txt',     '',          {'EMPTY:0000551', 'VH-Lab channel grouping format'}
    'vhspike2_channelgrouping.txt',    '',          {'EMPTY:0000551', 'VH-Lab channel grouping format'}
    'vhintan_intan2spike2time.txt',    '',          {'EMPTY:0000555', 'linear clock mapping text format'}
    '.*\.smr\>',                       '',          spike2
    'spike2data.smr',                  '',          spike2
    'stimtimes.txt',                   '',          {'EMPTY:0000553', 'VH-Lab stimulus trigger times format'}
    'verticalblanking.txt',            '',          {'EMPTY:0000554', 'VH-Lab vertical blanking times format'}
    'stims.mat',                       '',          {'EMPTY:0000585', 'NewStim stimulus record MAT layout'}
    '#\.epochprobemap.txt\>',          '',          {'EMPTY:0000552', 'NDI epoch probe map format'}
    '#_\d{6}_\d{6}\.rhd\>',             'intan',     {'EMPTY:0000549', 'Intan RHD format'}
    '#_\d{6}_\d{6}\._epochprobemap\.txt\>', '',     {'EMPTY:0000552', 'NDI epoch probe map format'}
    '#\.mat\>',                        'dabrowska', {'EMPTY:0000556', 'Dabrowska lab MAT layout'}
    '#.rhd',                           '',          {'EMPTY:0000549', 'Intan RHD format'}           % Proposed (not decided)
    '#.epochprobemap.ndi',             '',          {'EMPTY:0000552', 'NDI epoch probe map format'} % Proposed (not decided)
    };
term = [];
found = false;
for k = 1:size(T, 1)
    if strcmp(char(v1pattern), T{k, 1}) && (isempty(T{k, 2}) || strcmpi(char(ndrReader), T{k, 2}))
        term = struct('node', T{k, 3}{1}, 'name', T{k, 3}{2});
        found = true;
        return;
    end
end
end
