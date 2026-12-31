function t = recordingVariable(name)
%RECORDINGVARIABLE The variable term of a recording observation of the modality NAME.
%
%   T = did2.convert.recordingVariable(NAME) is the {node, name} term a
%   recording observation of the modality variable NAME (the `variable` of
%   an entry of did2.convert.recordingModality) takes. Moved out of
%   did2.convert.resolveEpochProbemap's private recordingVariable, which now
%   calls it, so NDI-matlab's v2 epoch writer (VH-Lab/NDI-matlab#1270)
%   writes the same terms migration writes.
%
%   The decisions: Jess Haley, 2026-11-03, [voltage AFO, current
%     NCIT] (did-schema did_v2_go_forward_class_audit.md): "the recording
%     observation's variable for a voltage is AFO:AFR_0001916 "voltage" and for
%     a current NCIT:C48434 "Electrical Current"". Written by node and name, so
%     the node is there before did-schema registers AFO:AFR_0001916 (siblings
%     first). Jess Haley, 2026-11-30, [imaging intensity is the
%     registered term]: an imaging row's variable is NCIT:C221750 "Imaging Signal
%     Intensity" (did2.convert.recordingModality names it). A `spikes` row's spike times
%     (recordingModality's 'spike') are GO:0001508 "action potential" (registered),
%     the variable a sorted unit's train takes too: [spike times share one variable, the subject decides]
%     (Jess Haley, 2026-11-30, same document); the row's observation is about
%     the row's subject (the animal), which tells it from a unit's train. It was
%     the bare name "spike", with no node, before. Any other variable is looked
%     up by name, as before.
%
%   See also did2.convert.recordingModality, did2.convert.registeredTerm.
switch char(name)
    case 'voltage'
        t = did2.convert.registeredTerm('AFO:AFR_0001916', 'voltage');
    case 'current'
        t = did2.convert.registeredTerm('NCIT:C48434', 'Electrical Current');
    case 'spike'
        t = did2.convert.registeredTerm('GO:0001508', 'action potential');
    case 'Imaging Signal Intensity'
        t = did2.convert.registeredTerm('NCIT:C221750', 'Imaging Signal Intensity');
    otherwise
        t = did2.convert.registeredTerm('', name);
end
end
