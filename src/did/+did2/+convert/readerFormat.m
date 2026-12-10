function [out, found] = readerFormat(direction, value)
%READERFORMAT Map an NDR reader string to its file-format term, and back.
%
%   [TERM, FOUND] = did2.convert.readerFormat('toTerm', READERSTRING) is the
%   file-format term {node, name} (did2.build.term) of an NDR reader string,
%   FOUND false (TERM []) when the table below has no term for it.
%
%   [READERSTRING, FOUND] = did2.convert.readerFormat('toReaderString', TERM)
%   is the NDR reader string of a format term, matched BY NODE first, then by
%   name ([vocabulary nodes]); FOUND false ('' ) when the term is not in the
%   table.
%
%   Decided by Jess Haley, 2026-12-01 [field renames for consistency]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, did-schema
%   #414): acquisition_reader.reader_string -> format, "a file-format term
%   (EDAM where it exists, else a new EMPTY term; code maps the term to NDR's
%   reader string, siblings first)". This is that map. The did-schema switch
%   keeps `reader_string` for now (the reader design is undecided), so the
%   migrators write the string on every schema; the map is used only to read
%   a `format` term back (did2.convert.roundtrip.daqreader, _ndr).
%
%   ONE READER STRING PER TERM, BOTH WAYS. NDR (VH-Lab/NDR-matlab
%   resource/ndr_reader_types.json) accepts several strings for one reader
%   ('tiffstack', 'tiff', 'tif', 'multipagetiff'); the v1 document stores the
%   one its writer chose, and the migration is lossless, so a term maps from
%   exactly one string and back to that same string. Another spelling of the
%   same reader has no term here (FOUND false) and the migrator keeps it as
%   it was written.
%
%   THE TABLE HOLDS ONLY TERMS THAT EXIST. Searched 2026-12-10: did-schema's
%   term registry (schemas/registry/did_v2_term_registry.json, main
%   3223326b), then EDAM on OLS4 (www.ebi.ac.uk/ols4/api/search,
%   ontology=edam). EDAM has a term for TIFF (format_3591, registered), MPEG-4
%   (format_3997, registered) and AVI (format_3990, not yet registered). It has
%   none for Intan RHD, CED SMR/SON, SpikeGadgets REC, TDT SEV, Axon ABF,
%   White Matter, BJG, Dabrowska, SpikeGLX, PrairieView, VLD or a NANSEN image
%   stack, and `neo` names a library, not a format. The decision says a new
%   EMPTY term for those; none is minted here (the team mints terms). Until
%   one is, a reader string with no term finds none.
%
%   See also did2.convert.migrators_j.daqreader,
%            did2.convert.roundtrip.daqreader.
arguments
    direction (1,:) char {mustBeMember(direction, {'toTerm', 'toReaderString'})}
    value
end
% {reader string (NDR's, as a v1 document stores it), format node, format name}
T = { ...
    'tiffstack', 'EDAM:format_3591', 'TIFF'; ...
    'mp4',       'EDAM:format_3997', 'MPEG-4'; ...
    'avi',       'EDAM:format_3990', 'AVI'};
found = false;
switch direction
    case 'toTerm'
        out = [];
        if ~(ischar(value) || (isstring(value) && isscalar(value)))
            return;
        end
        k = find(strcmp(T(:, 1), char(value)), 1);
        if ~isempty(k)
            out = did2.build.term(T{k, 2}, T{k, 3});
            found = true;
        end
    case 'toReaderString'
        out = '';
        if iscell(value) && ~isempty(value); value = value{1}; end
        if ~isstruct(value) || isempty(value); return; end
        value = value(1);
        k = [];
        if isfield(value, 'node') && ~isempty(strtrim(char(value.node)))
            k = find(strcmpi(T(:, 2), strtrim(char(value.node))), 1);
        elseif isfield(value, 'name') && ~isempty(strtrim(char(value.name)))
            k = find(strcmpi(T(:, 3), strtrim(char(value.name))), 1);
        end
        if ~isempty(k)
            out = T{k, 1};
            found = true;
        end
end
end
