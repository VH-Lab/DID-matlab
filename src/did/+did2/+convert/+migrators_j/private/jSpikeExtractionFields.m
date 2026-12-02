function names = jSpikeExtractionFields()
%JSPIKEEXTRACTIONFIELDS The fifteen settings of a v1 spike extraction block.
%
%   NAMES = jSpikeExtractionFields() is the field list NDI's templates give
%   `spike_extraction_parameters` and `spike_extraction_parameters_modification`
%   (database_documents/apps/spikeextractor/*.json at the locked NDI-matlab
%   `main`; jSpikeExtractionSettings has the evidence).
%
%   [unknown v1 field carries the document] (Decided by Jess Haley,
%   2026-12-01, did-schema did_v2_go_forward_class_audit.md): "a v1 field a
%   migrator does not know ... makes the document carry whole as v1 instead
%   of being written as a name-only variable, so the term check never refuses
%   it and nothing is lost". The two migrators give jRawAccount this list, not
%   the block's own fields, so a field outside it is unplaced and the document
%   is carried (carry-100, [fields outside the template are malformed]).
%
%   Shared helper for the Brainstorm-J (+migrators_j) method_parameters fold.
names = {'center_range_time', 'overlap', 'read_time', 'refractory_time', ...
    'spike_start_time', 'spike_end_time', 'do_filter', 'filter_type', ...
    'filter_low', 'filter_high', 'filter_order', 'filter_ripple', ...
    'threshold_method', 'threshold_parameter', 'threshold_sign'};
end
