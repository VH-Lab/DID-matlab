function chemicals = jMixtureTable(raw)
%JMIXTURETABLE The rows of a v1 `mixture_table`, as the chemicals jDoseBodies
%   and jTreatmentBodies take.
%
%   CHEMICALS = jMixtureTable(RAW). NDI writes the table with
%   ndi.database.fun.writetablechar: a CSV with a HEADER row
%   (ontologyName,name,value,ontologyUnit,unitName), and double-quoted cells
%   that may hold commas. Every writer on NDI-matlab origin/main does
%   (+birren/TreatmentCreator.m, +birren/createSayaTreatments.m,
%   +hunsberger/TreatmentCreator.m, +babu/TreatmentCreator.m). The header's
%   column names are used when present; a table with no header is read by
%   position in the same order (node, name, value, unit node, unit name).
%   (The reader this replaces split on every comma and kept the header as a
%   chemical, the same defect resolveDeferredBaths' parseMixture records.)
%
%   Each row becomes
%       substance     {node, name}
%       source_value  [] or the row's number
%       source_unit   [] or the row's unit as a term: through the bath unit
%                     table (did2.convert.bathTermCorrections 'unit'), else
%                     as did2.convert.registeredTerm gives it
%
%   THE UNIT. Decided by Jess Haley, 2026-11-30 [treatment units corrected
%   like baths] (did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#486, answer "9. A"): the correction [bath units
%   corrected, not synonyms] makes for a bath table applies to a v1 drug
%   treatment's table too, through the same table: `OM:MolarVolumeUnit`
%   "Molar" is written as the registered `om:molar` "molar", and `OM:Acidity`
%   "pH" as `UO:0000196` "pH". A row is the v1 node AND its unit name,
%   ignoring case, so `OM:MolarVolumeUnit` under another name (e.g. "mM") is
%   written as given. This reader is where every treatment path's v1 unit
%   becomes a term (treatment_drug's mixture_table; jDoseValue and
%   jDoseBodies write what it returns; virus_injection and treatment state no
%   unit), and the round trip reverses it (did2.convert.roundtrip.
%   treatment_drug).
%
%   Always returns >= 1 record (a blank one when nothing parses) so the
%   formulation still names one ingredient; the blank is the curator's signal.

chemicals = struct('substance', {}, 'source_value', {}, 'source_unit', {});
if isstring(raw); raw = char(raw); end
if ischar(raw) && ~isempty(strtrim(raw))
    lines = regexp(raw, '\r?\n', 'split');
    col = struct('node', 1, 'name', 2, 'value', 3, 'unode', 4, 'uname', 5);
    for i = 1:numel(lines)
        line = strtrim(lines{i});
        if isempty(line); continue; end
        cells = regexp(line, '("([^"]|"")*"|[^,]*)(,|$)', 'tokens');
        cells = cellfun(@(c) unquote(c{1}), cells, 'UniformOutput', false);
        if strcmpi(cells{1}, 'ontologyName')       % the header row
            col = headerColumns(cells, col);
            continue;
        end
        node = cellAt(cells, col.node);
        name = cellAt(cells, col.name);
        if isempty(node) && isempty(name); continue; end
        value = [];
        v = cellAt(cells, col.value);
        if ~isempty(v)
            value = str2double(v);
        end
        unit = [];
        unode = cellAt(cells, col.unode);
        uname = cellAt(cells, col.uname);
        if ~isempty(unode) || ~isempty(uname)
            % [treatment units corrected like baths] (header)
            unit = did2.convert.bathTermCorrections('unit', unode, uname);
        end
        chemicals(end+1) = struct('substance', substanceTerm(node, name), ...
            'source_value', value, 'source_unit', unit); %#ok<AGROW>
    end
end
if isempty(chemicals)
    chemicals(end+1) = struct('substance', jOntologyTerm('', ''), ...
        'source_value', [], 'source_unit', []);
end
end

function t = substanceTerm(node, name)
%SUBSTANCETERM The chemical's term: the registry's for its node, else, where
%   the node is a registered row's `equivalent`, that row's node and name.
%   [fixture terms F21-F26] (Decided by Jess Haley, 2026-12-01, did-schema
%   did_v2_go_forward_class_audit.md), F25: "CHEBI:2611 alprazolam is
%   registered with NCIT:C227 as its `equivalent`, as [bath chemicals take
%   ChEBI] does, the writer correcting the node" (Hunsberger writes
%   NCIT:C227). The round trip compares the two nodes as one row
%   (+roundtrip/private/sameMixture).
t = jOntologyTerm(node, name);
if isempty(node)
    return;
end
try
    ix = did2.schema.termIndex();
catch
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present || ~isfield(ix, 'byEquivalent')
    return;
end
key = did2.schema.curieKey(node);
if ~isKey(ix.byNode, key) && isKey(ix.byEquivalent, key)
    e = ix.byEquivalent(key);
    t = struct('node', char(e.node), 'name', char(e.name));
end
end

function col = headerColumns(cells, col)
names = {'ontologyName', 'node'; 'name', 'name'; 'value', 'value'; ...
    'ontologyUnit', 'unode'; 'unitName', 'uname'};
for k = 1:size(names, 1)
    hit = find(strcmpi(cells, names{k, 1}), 1);
    if ~isempty(hit)
        col.(names{k, 2}) = hit;
    end
end
end

function c = cellAt(cells, k)
c = '';
if k <= numel(cells)
    c = strtrim(cells{k});
end
end

function t = unquote(t)
t = strtrim(t);
if numel(t) >= 2 && t(1) == '"' && t(end) == '"'
    t = strrep(t(2:end-1), '""', '"');
end
end
