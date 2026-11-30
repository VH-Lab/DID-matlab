function tf = isSpikeTimesObservation(body, subjectOf)
%ISSPIKETIMESOBSERVATION Is BODY a sorted unit's spike-times observation?
%
%   TF = did2.convert.isSpikeTimesObservation(BODY, SUBJECTOF). BODY is a
%   document struct (a did2.document's toStruct). TF is true when it is an
%   `observation` whose value kind is `time` and whose variable is GO:0001508
%   "action potential" (by node) -- did2.convert.hasSpikeTimesVariable -- AND
%   whose subject (`entity_id`) is a sorted unit
%   (did2.convert.isSortedUnitEntity): the per-epoch spike train
%   did2.convert.resolveEpochProbemap makes from a sorted unit's element_epoch
%   ([spike trains as epoch bodies], [spike train variable], Jess Haley,
%   2026-10-21).
%
%   SUBJECTOF finds the subject's document by id: a containers.Map from id to
%   document struct, or a function handle @(id) returning the struct ([] when
%   there is none). It is required: the variable alone does not tell a unit's
%   train from a recording.
%
%   THE SUBJECT DECIDES. [spike times share one variable, the subject
%   decides] (Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): a sorted neuron's spike
%   train and a probe's own spike-time recording (the v1 probe-map `spikes`
%   row: the acquisition system detected spikes on the probe, unsorted) both
%   take the variable GO:0001508. They differ by subject (the neuron vs the
%   animal) and method. So an observation with that variable is a unit's
%   train only when its subject is a sorted unit; otherwise (the animal, a
%   subject this batch does not hold) it is a recording, and TF is false.
%
%   One definition, read by the pass that links a stimulus response to it
%   (did2.convert.resolveResponseParameters), by the round trips that
%   rebuild the v1 response and its parameters from that link
%   (did2.convert.roundtrip.stimulus_response_scalar,
%   did2.convert.roundtrip.stimulus_response_scalar_parameters_basic):
%   [response computed from the spike times] (Jess Haley, 2026-11-12), and by
%   NDI-matlab's ndi.migrate.internal.recordingObservation, which checks it
%   agrees (TestProbeSubjectFromRecordings).
%
%   See also did2.convert.statementKind, did2.convert.isSortedUnitEntity.

arguments
    body
    subjectOf {mustBeSubjectLookup}
end

tf = false;
if ~did2.convert.hasSpikeTimesVariable(body)
    return;
end
about = '';
if isfield(body, 'depends_on') && ~isempty(body.depends_on)
    deps = body.depends_on;
    if iscell(deps); deps = [deps{:}]; end
    for k = 1:numel(deps)
        if isfield(deps(k), 'name') && strcmp(char(deps(k).name), 'entity_id')
            if isfield(deps(k), 'value') && ~isempty(deps(k).value)
                about = char(deps(k).value);
            elseif isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
                about = char(deps(k).document_id);
            end
            break;
        end
    end
end
if isempty(about)
    return;
end
subject = [];
if isa(subjectOf, 'containers.Map')
    if isKey(subjectOf, about)
        subject = subjectOf(about);
    end
else
    subject = subjectOf(about);
end
tf = did2.convert.isSortedUnitEntity(subject);
end

function mustBeSubjectLookup(x)
if ~(isa(x, 'containers.Map') || isa(x, 'function_handle'))
    error('did2:convert:isSpikeTimesObservation:subjectOf', ...
        'SUBJECTOF must be a containers.Map (id -> document struct) or a function handle.');
end
end
