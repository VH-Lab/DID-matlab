function result = fromV1Database(srcPath, dstPath, options)
%FROMV1DATABASE did_v1 database -> V_eta database, per-document pass only.
%
%   RESULT = did2.convert.fromV1Database(SRCPATH, DSTPATH) reads every
%   document body out of the v1 source at SRCPATH, runs it through
%   did2.convert.v1_to_v2 at TargetVersion 'V_eta', and inserts the
%   successful did2.document instances into a fresh did2.database.sqlitedb
%   at DSTPATH.
%
%   THIS IS PASS 1 ONLY. The batch post-passes (epochMint,
%   resolveSessionAnchors, ...) and the NDI second pass that complete a
%   V_eta migration need the whole document set and run in
%   ndi.migrate.local, which is the way to migrate an NDI dataset.
%
%   SRCPATH may be either:
%     - a file (e.g. *.sqlite) - read via did2.convert.readers.sqliteV1
%       as a did.implementations.sqlitedb file.
%     - a directory             - read via did2.convert.readers.dumbJsonV1
%       as a did.implementations.matlabdumbjsondb tree.
%
%   Quarantine entries produced by v1_to_v2 are written as a JSON array
%   to <DSTPATH>.quarantine.json. The function returns the result struct
%   v1_to_v2 returns (`migrated`, `quarantine`, `summary`, ...) and
%   `migration_record`: {migration_id, report_id, migration_ids, report_ids,
%   report} (one record per dataset, [one migration document per dataset]),
%   and `carried_as_v1`, the report of did2.convert.carryUnchangedAsV1: each
%   document pass 1 passed through unchanged is stored as its v1 source,
%   stamped did_v1, as ndi.migrate.local stores it.
%
%   THE MIGRATION RECORD. A DID-only run writes its own record (Decided by
%   Jess Haley, 2026-11-01 [migration record writer], did-schema
%   did_v2_go_forward_class_audit.md): one `migration` document and its
%   report, a JSON file attached as an `opaque_body`
%   (did2.convert.migrationRecord), added to DSTPATH with the migrated
%   documents. The run's report is begun here, so it lists every gap and
%   carry of this run and nothing of an earlier one
%   (did2.convert.migrationReport). Its counts add `source_documents` (read)
%   and `quarantined`. When the run migrated nothing, no record is written.
%
%   Options (name-value):
%     Validate     (1,1 logical, default true)  - validate each migrated
%                  document against its V_eta schema.
%     SchemaCache  (default [])                 - override the shared
%                  did2.schema.cache singleton (test plumbing).
%     Verbose      (1,1 logical, default false) - print the v1_to_v2
%                  end-of-run summary.
%     Overwrite    (1,1 logical, default false) - refuse to overwrite
%                  an existing DSTPATH unless true. The quarantine file
%                  is treated symmetrically.
%
%   Errors:
%     did2:convert:badSourcePath  - SRCPATH is neither a file nor a
%                                   directory.
%     did2:convert:overwriteRefused - DSTPATH (or its quarantine
%                                   sidecar) already exists and
%                                   Overwrite was not requested.
%
%   See also: did2.convert.v1_to_v2,
%             did2.convert.readers.sqliteV1,
%             did2.convert.readers.dumbJsonV1,
%             did2.database.sqlitedb.

arguments
    srcPath (1,:) char
    dstPath (1,:) char
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.Verbose (1,1) logical = false
    options.Overwrite (1,1) logical = false
end

quarantineFile = [dstPath '.quarantine.json'];

if ~options.Overwrite
    if isfile(dstPath)
        error('did2:convert:overwriteRefused', ...
            ['Destination "%s" already exists. Pass Overwrite=true ' ...
             'to replace it.'], dstPath);
    end
    if isfile(quarantineFile)
        error('did2:convert:overwriteRefused', ...
            ['Quarantine sidecar "%s" already exists. Pass ' ...
             'Overwrite=true to replace it.'], quarantineFile);
    end
end

if options.Overwrite
    if isfile(dstPath)
        delete(dstPath);
    end
    if isfile(quarantineFile)
        delete(quarantineFile);
    end
end

if isfile(srcPath)
    bodies = did2.convert.readers.sqliteV1(srcPath);
elseif isfolder(srcPath)
    bodies = did2.convert.readers.dumbJsonV1(srcPath);
else
    error('did2:convert:badSourcePath', ...
        ['Source "%s" is neither a file nor a directory; ' ...
         'cannot infer reader.'], srcPath);
end

% this run's report, and nothing of an earlier run's ([migration record])
did2.convert.migrationReport('begin');
did2.convert.sessionLedger('clear');   % and none of its sessions noted
result = did2.convert.v1_to_v2(bodies, ...
    'TargetVersion', 'did_v2', ...
    'Validate', options.Validate, ...
    'SchemaCache', options.SchemaCache, ...
    'Verbose', options.Verbose);
% this run's pipeline ends here, so a document pass 1 passed through unchanged
% is stored as its v1 source, stamped did_v1 ([passthrough stays v1: how],
% Jess Haley, 2026-10-24), as ndi.migrate.local stores it; the record below
% describes what is stored (Waltham-Data-Science/did-schema#580)
if isfield(result, 'passthrough')
    [result.migrated, result.carried_as_v1] = did2.convert.carryUnchangedAsV1( ...
        reshape(result.migrated, 1, []), result.passthrough, bodies);
end

[records, report, tools] = did2.convert.migrationRecord(result.migrated, ...
    'Counts', struct('source_documents', result.summary.total, ...
        'quarantined', result.summary.quarantine_count), ...
    'Validate', options.Validate, 'SchemaCache', options.SchemaCache);
% [one migration document per dataset] (Jess Haley, 2026-11-03): a run of two
% or more datasets (or sessions, with no dataset) writes one record per
% dataset; RECORDS holds the (migration, report) pairs and REPORT one report
% each. migration_id / report_id are the first pair's; migration_ids /
% report_ids name every pair.
result.migration_record = struct('migration_id', '', 'report_id', '', ...
    'migration_ids', {{}}, 'report_ids', {{}}, 'report', {report}, ...
    'tool_ids', {cellfun(@(d) did2.document.idOf(d), tools, 'UniformOutput', false)});
if ~isempty(records)
    result.migration_record.migration_ids = cellfun(@(d) did2.document.idOf(d), ...
        records(1:2:end), 'UniformOutput', false);
    result.migration_record.report_ids = cellfun(@(d) did2.document.idOf(d), ...
        records(2:2:end), 'UniformOutput', false);
    result.migration_record.migration_id = result.migration_record.migration_ids{1};
    result.migration_record.report_id = result.migration_record.report_ids{1};
end

db = did2.database.sqlitedb(dstPath, 'SchemaCache', options.SchemaCache);
cleanup = onCleanup(@() db.close()); %#ok<NASGU>
if ~isempty(result.migrated)
    % TOOLS: the software entity the record names by software_id, where the
    % schema declares it ([migration record restored], Jess Haley, 2026-12-11)
    db.add([reshape(result.migrated, 1, []), records, reshape(tools, 1, [])], ...
        'Validate', options.Validate);
end

if ~isempty(result.quarantine)
    writeQuarantineFile(quarantineFile, result.quarantine);
end
end

function writeQuarantineFile(quarantineFile, quarantineStructArray)
text = jsonencode(quarantineStructArray);
fid = fopen(quarantineFile, 'w');
if fid < 0
    error('did2:convert:readerFailed', ...
        'Failed to open quarantine file "%s" for writing.', quarantineFile);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fwrite(fid, text, 'char');
end
