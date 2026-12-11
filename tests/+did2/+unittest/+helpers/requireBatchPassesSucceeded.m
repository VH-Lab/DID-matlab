function failed = requireBatchPassesSucceeded(label, result, exempt)
%REQUIREBATCHPASSESSUCCEEDED Throw if any guarded batch post-pass failed.
%
%   FAILED = did2.unittest.helpers.requireBatchPassesSucceeded(LABEL, RESULT,
%   EXEMPT) reads EVERY field of RESULT and finds each report that
%   did2.unittest.helpers.runBatchPass left with a non-empty `pass_failed`.
%   If any of them is not named in EXEMPT, it throws
%   `did2:unittest:batchPassFailed`, naming each failed pass and its message.
%   FAILED lists the failed passes it found (exempt ones included).
%
%   WHY IT READS EVERY FIELD AND NOT A LIST OF THEM (VH-Lab/DID-matlab#640).
%   The corpus drivers used to assert on a hand-kept list of report fields
%   (`for passField = {...}`). A pass missing from that list was not gated at
%   all: in corpus run 48655007217 `did2.convert.resolveValidIntervals` threw on
%   every corpus and JH, B, Dab and PRED still passed, because
%   `valid_interval_decompose` was in neither list. Reading every field turns
%   the default round: a pass is gated unless it is named in EXEMPT, so a new
%   pass is gated the day it is wired, and an exemption is a line someone wrote.
%
%   EXEMPT is a cell of report-field names whose failure is printed but does
%   not throw. Each caller keeps its exemptions beside the comment that records
%   why; this function does not decide them.
%
%   Prints its denominator first (Operating Rule 5): how many fields of RESULT
%   it read, how many carry a pass failure, and how many of those are exempt.
%
%   See also: did2.unittest.helpers.runBatchPass,
%   did2.unittest.helpers.batchPassFailure.

arguments
    label (1,:) char
    result (1,1) struct
    exempt cell = {}
end

fields = fieldnames(result);
failed = {};
fatal = {};
exemptHit = {};
for k = 1:numel(fields)
    field = fields{k};
    msg = did2.unittest.helpers.batchPassFailure(result, field);
    if isempty(msg); continue; end
    rep = result.(field);
    passName = field;
    if isfield(rep, 'pass') && (ischar(rep.pass) || isstring(rep.pass)) ...
            && ~isempty(rep.pass)
        passName = char(rep.pass);
    end
    line = sprintf('%s (`%s.pass_failed`): %s', passName, field, msg);
    failed{end+1} = passName; %#ok<AGROW>
    if any(strcmp(field, exempt))
        exemptHit{end+1} = line; %#ok<AGROW>
    else
        fatal{end+1} = line; %#ok<AGROW>
    end
end

fprintf(['[%s] batch post-pass gate: %d result field(s) read; %d carry a ' ...
    'pass failure (%d fatal, %d exempt); %d field(s) exempt: %s\n'], ...
    label, numel(fields), numel(failed), numel(fatal), numel(exemptHit), ...
    numel(exempt), strjoin(exempt, ', '));
for k = 1:numel(exemptHit)
    fprintf('[%s]   EXEMPT, NOT FATAL: %s\n', label, exemptHit{k});
end
for k = 1:numel(fatal)
    fprintf('[%s]   *** FATAL: %s\n', label, fatal{k});
end

if ~isempty(fatal)
    error('did2:unittest:batchPassFailed', ...
        '%d batch post-pass(es) FAILED and left their documents in pass-1 form: %s', ...
        numel(fatal), strjoin(fatal, '; '));
end
end
