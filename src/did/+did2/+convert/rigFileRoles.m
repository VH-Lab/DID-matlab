function R = rigFileRoles()
%RIGFILEROLES The epoch file role variable and its closed list of values.
%
%   R = did2.convert.rigFileRoles() is a struct of {node, name} terms:
%     variable            EMPTY:0000600 epoch file role
%     recorded            EMPTY:0000601 recorded signals
%     probeMap            EMPTY:0000602 probe map
%     stimulusParameters  EMPTY:0000603 stimulus parameters
%     stimulusEvents      EMPTY:0000604 stimulus events
%     clock               EMPTY:0000605 clock synchronization
%     other               NCIT:C17649   Other
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-27 [rig file kinds state their role]: "each epoch file format
%   assertion of a rig gets a second condition, an 'epoch file role'
%   variable (a new EMPTY term) with one term from a closed list: recorded
%   signals, probe map, stimulus parameters, stimulus events, clock
%   synchronization, other." The nodes are did-schema
%   schemas/registry/binding_registry_meta.json, condition_bindings
%   `epoch file role` (did-schema #653; the decision's "other" is
%   NCIT:C17649 Other there). This is the one place DID-matlab spells them.
%
%   See also did2.convert.rigFileFormat, did2.convert.rigPlan.

t = @(node, name) struct('node', node, 'name', name);
R = struct( ...
    'variable', t('EMPTY:0000600', 'epoch file role'), ...
    'recorded', t('EMPTY:0000601', 'recorded signals'), ...
    'probeMap', t('EMPTY:0000602', 'probe map'), ...
    'stimulusParameters', t('EMPTY:0000603', 'stimulus parameters'), ...
    'stimulusEvents', t('EMPTY:0000604', 'stimulus events'), ...
    'clock', t('EMPTY:0000605', 'clock synchronization'), ...
    'other', t('NCIT:C17649', 'Other'));
end
