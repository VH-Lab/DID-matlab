function map = fieldRenames()
%FIELDRENAMES The v2 field names the flat layout renames, old name -> new name.
%
%   MAP = did2.schema.fieldRenames() is a struct: each field is an old (nested
%   layout) name, its value the name the flat schema gives it. Two decisions of
%   did-schema docs/plans/did_v2_go_forward_class_audit.md (did-schema #414):
%
%     Decided by Jess Haley, 2026-12-01 [field renames for consistency]:
%       global_identifier -> global_identifiers   (entity)
%       file_pattern      -> file_patterns        (epoch_file_pattern)
%       epoch_map_pattern -> probe_map_patterns   (epoch_file_pattern)
%       epoch_map_format  -> probe_map_class      (epoch_file_pattern; the
%                                                  name decided by Jess
%                                                  Haley, 2026-12-10)
%       filename          -> file_name            (data_body)
%       file_regex        -> file_patterns        (epoch_parameter_reader; the
%                                                  char becomes a one-entry list)
%     acquisition_reader.reader_string is NOT renamed: the did-schema switch
%     keeps it (the reader design is undecided), so the migrators write it as
%     on V2 on every schema. A `format` term is still read back as a
%     fallback (did2.convert.roundtrip.daqreader, did2.convert.readerFormat).
%     Decided by Jess Haley, 2026-12-01 [timestamps, entity_type and text_kind]:
%       file_created      -> file_creation_timestamp      (data_body)
%       file_modified     -> file_modification_timestamp  (data_body)
%
%   Only the names; whether a given schema uses the new one is
%   did2.schema.renamedField (a writer) or did2.schema.renamedFieldOf (a
%   reader of a document in either layout). entity.type -> entity_type is not
%   here (a separate build of the same decision line).
%
%   See also did2.schema.renamedField, did2.schema.renamedFieldOf.

map = struct( ...
    'global_identifier', 'global_identifiers', ...
    'file_pattern',      'file_patterns', ...
    'epoch_map_pattern', 'probe_map_patterns', ...
    'epoch_map_format',  'probe_map_class', ...
    'filename',          'file_name', ...
    'file_regex',        'file_patterns', ...
    'file_created',      'file_creation_timestamp', ...
    'file_modified',     'file_modification_timestamp');
end
