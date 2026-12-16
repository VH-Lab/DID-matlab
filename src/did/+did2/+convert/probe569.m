function probe569(site, b)
%PROBE569 Throwaway measurement (did-schema#569): prints one line per nested
%   body a nested reader is handed. Never merged.
try
    cls = ''; st = '';
    if isa(b, 'did2.document'); b = b.documentProperties; end
    if isstruct(b) && isscalar(b) && isfield(b, 'document_class') && isstruct(b.document_class)
        if isfield(b.document_class, 'class_name'); cls = char(string(b.document_class.class_name)); end
        if isfield(b.document_class, 'schema_version'); st = char(string(b.document_class.schema_version)); end
    end
    blocks = '';
    if isstruct(b) && isscalar(b); blocks = strjoin(fieldnames(b)', ','); end
    s = dbstack(1);
    names = {s.name};
    t = names(contains(names, 'test', 'IgnoreCase', true));
    fprintf('NESTED569|%s|%s|%s|%s|%s|%s\n', site, cls, st, blocks, ...
        strjoin(names(1:min(5, end)), '<'), strjoin(t, '<'));
catch
end
end
