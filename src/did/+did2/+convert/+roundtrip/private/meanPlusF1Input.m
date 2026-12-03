function [ins, responseType, bad] = meanPlusF1Input(ins, leaf)
%MEANPLUSF1INPUT The mean+F1 calculation a tuning curve names as its source,
%   taken off its inputs, and the v1 response type it restates.
%
%   [INS, RESPONSETYPE, BAD] = meanPlusF1Input(INS, LEAF). [a tuning curve
%   from mean+F1 names its calculation] (Decided by Jess Haley, 2026-12-02,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md): a v1 tuning
%   curve of response_type 'mean+F1' is migrated with no response type and
%   the mean+F1 calculation as its last input (+migrators_j/private/
%   jCalculation.m meanPlusF1Source). When the last of INS is a response of
%   response_type 'mean+F1' (did2.convert.tuningBatchIndex 'response'), it is
%   no v1 edge: it is removed from INS and RESPONSETYPE is 'mean+F1', the v1
%   properties.response_type. Otherwise INS is unchanged and RESPONSETYPE is
%   ''.
%
%   BAD lists what has no v1 place: a value that also states a response type,
%   or a mean+F1 input that is not the response the first input (the v1
%   stimulus_tuningcurve_id) is built from
%   (did2.convert.tuningBatchIndex 'curveResponse').

responseType = '';
bad = {};
if isempty(ins)
    return;
end
last = ins{end};
[r, found] = did2.convert.tuningBatchIndex('response', last);
if ~found || ~strcmp(r.response_type, 'mean+F1')
    return;
end
value = getIn(leaf, 'tuning_curve', 'value');
if isstruct(value) && isfield(value, 'response_type')
    bad{end+1} = sprintf(['the mean+F1 input %s beside a stated response type ' ...
        '([a tuning curve from mean+F1 names its calculation])'], last);
end
curveResponse = '';
if numel(ins) >= 2
    curveResponse = did2.convert.tuningBatchIndex('curveResponse', ins{1});
end
if ~strcmp(curveResponse, last)
    bad{end+1} = sprintf(['the mean+F1 input %s is not the response its tuning ' ...
        'curve is built from ([a tuning curve from mean+F1 names its calculation])'], last);
end
ins = ins(1:end - 1);
responseType = 'mean+F1';
end
