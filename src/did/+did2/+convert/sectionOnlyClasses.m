function [names, containers] = sectionOnlyClasses(v1Name)
%SECTIONONLYCLASSES The v1 classes that only ever appear as a section of another document.
%
%   NAMES = did2.convert.sectionOnlyClasses() returns every such v1 class
%   name, a 1xN cell of char.
%   [TF, CONTAINERS] = did2.convert.sectionOnlyClasses(V1NAME) returns
%   whether V1NAME is one (logical) and the v1 classes whose documents hold it
%   as a section (a 1xM cell of char; {} when V1NAME is not one).
%
%   Decided by Jess Haley, 2026-12-11 [section-only classes fold in]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): "a v1 class that
%   only ever appears as a section inside another document (calculator,
%   epochid, stimulus_response, ngrid, geneExpression, imageStack_parameters
%   and the others) has one rule: inside a document, the migrator of the
%   containing document folds its fields into what it writes; a standalone
%   document of such a class is malformed, stays in v1, and is reported by id
%   with the reason. This replaces the four treatments in use."
%
%   The four treatments it replaces (DID-matlab V2 before this change):
%     app, calculator, epochid, stimulus_response,
%     stimulus_response_scalar_parameters   carried as malformed, carry-100
%                                           ([last rename-pass classes])
%     ngrid                                 carried needs_mapping, a row of its own
%     hartley_reverse_correlation,
%     reverse_correlation,
%     speed_tuning_bootstrap                carried, each with a row of its own
%                                           (did2.convert.noMigratorCarryRows)
%     geneExpression                        passed through by its migrator
%     imageStack_parameters, epochclocktimes,
%     filter, mock                          no route at all: quarantined
%   Every one is now the first: v1_to_v2 carries a standalone document of a
%   class listed here whole as v1, cites carry-100 (malformed), and its
%   `carried_as_v1` note names the class, the containing classes and the
%   decision; the run's migration report lists it by id with that reason.
%
%   THE LIST is every class NDI-matlab (locked `main`) and NDIcalc-vis-matlab
%   name as a superclass of another template whose own documents no writer
%   makes, i.e. every superclass with no migrator of its own
%   (did2.convert.rawV1Classes), `base` aside. testSectionOnlyClasses checks
%   that against the templates in tests/+did2/fixtures/ndi_templates, so a
%   new section-only template cannot fall to the quarantine route unnoticed.
%   NDIcalc-vis-matlab +ndi/+calc/+vis/contrast_sensitivity.m writes a
%   `stimulus_response_scalar_parameters` as a leaf (its mock documents);
%   such a document is malformed under this rule, as it was before.
%
%   CONTAINERS is documentation (the classes whose migrators read the
%   section), read from the templates' `superclasses`; it is not used to
%   route anything.
%
%   See also did2.convert.v1_to_v2, did2.convert.rawV1Classes,
%            did2.convert.noMigratorCarryRows.

arguments
    v1Name {mustBeTextScalar} = ''
end
table = { ...
    'app', ...
        {'jrclust_clusters', 'kiasort_clusters', 'kilosort_clusters', 'valid_interval', 'spike_extraction_parameters', 'spike_extraction_parameters_modification', 'spikewaves', 'sorting_parameters', 'spike_clusters', 'binnedspikeratevm', 'vmspikefilteringparameters', 'vmspikefit', 'calculator', 'ensemble', 'neuron_extracellular'}; ...
    'calculator', ...
        {'simple_calc', 'tuningcurve_calc', 'contrastsensitivity_calc', 'contrasttuning_calc', 'hartley_calc', 'oridirtuning_calc', 'spatial_frequency_tuning_calc', 'speedtuning_bootstrap_calc', 'speedtuning_calc', 'temporal_frequency_tuning_calc'}; ...
    'epochid', ...
        {'spikewaves', 'binnedspikeratevm', 'vmspikefilteringparameters', 'vmspikefit', 'vmspikesummary', 'element_epoch', 'ensemble', 'epochclocktimes', 'daqmetadatareader_epochdata_ingested', 'daqreader_epochdata_ingested', 'openminds_stimulus', 'stimulus_bath', 'stimulus_parameter', 'stimulus_parameter_table', 'stimulus_presentation'}; ...
    'stimulus_response',                   {'stimulus_response_scalar'}; ...
    'stimulus_response_scalar_parameters', {'stimulus_response_scalar_parameters_basic'}; ...
    'ngrid',                               {'ontologyImage', 'reverse_correlation', 'speed_tuning_bootstrap'}; ...
    'geneExpression',                      {'spatialGeneExpressionPyramid'}; ...
    'imageStack_parameters',               {'image', 'imageStack'}; ...
    'hartley_reverse_correlation',         {'hartley_calc'}; ...
    'reverse_correlation',                 {'hartley_reverse_correlation'}; ...
    'speed_tuning_bootstrap',              {'speedtuning_bootstrap_calc'}; ...
    'epochclocktimes',                     {'pyraview'}; ...
    'filter',                              {'pyraview'}; ...
    'mock',                                {'demoNDIMock'}};
if nargin > 0 && ~isempty(char(v1Name))
    i = find(strcmp(table(:, 1), char(v1Name)), 1);
    names = ~isempty(i);
    if names
        containers = table{i, 2};
    else
        containers = {};
    end
    return;
end
names = table(:, 1)';
containers = table(:, 2)';
end
