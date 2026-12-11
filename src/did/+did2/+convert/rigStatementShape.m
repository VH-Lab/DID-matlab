function tf = rigStatementShape(cache)
%RIGSTATEMENTSHAPE True when the schema in use states a rig's setup as statements.
%
%   TF = did2.convert.rigStatementShape() asks the migration's schema
%   (did2.schema.migrationCache, else the shared did2.schema.cache); TF =
%   ...(CACHE) asks CACHE.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the rig]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, tracked in
%   Waltham-Data-Science/did-schema#414): `acquisition_configuration`,
%   `acquisition_reader`, `epoch_file_pattern` and `epoch_parameter_reader`
%   retire; the rig is its `device` entity (the v1 daqsystem id) with
%   assertions about it (the v1 filenavigator, daqreader and
%   daqmetadatareader ids), and a 'read by' relation to the reading program.
%
%   The siblings change first (did-schema CLAUDE.md section 3), and DID-matlab
%   CI reads did-schema `main`, which still declares the four classes. So the
%   new shape is written only when the schema in use no longer offers ANY of
%   the four: each is absent, or listed as retired in
%   class_disposition_meta.json (did2.schema.retiredIndex). On did-schema
%   `main` this is false and every migrator behaves exactly as before.
%
%   See also did2.convert.rigStatementTerms, did2.convert.resolveRigStatements.
if nargin < 1 || isempty(cache)
    cache = did2.schema.migrationCache();
    if isempty(cache)
        cache = did2.schema.cache.shared();
    end
end
CLASSES = {'acquisition_configuration', 'acquisition_system', 'acquisition_reader', ...
    'epoch_file_pattern', 'epoch_parameter_reader'};
ix = struct('present', false);
try
    ix = did2.schema.retiredIndex(cache.classDisposition);
catch
end
tf = true;
for k = 1:numel(CLASSES)
    c = CLASSES{k};
    if ~cache.hasClass(c)
        continue;
    end
    if isstruct(ix) && isfield(ix, 'present') && ix.present && isKey(ix.byName, c)
        continue;   % declared, but retired
    end
    tf = false;
    return;
end
end
