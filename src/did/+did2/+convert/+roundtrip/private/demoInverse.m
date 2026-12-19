function [v1, spec] = demoInverse(bodies, v1Class)
%DEMOINVERSE A v1 `demoNDI` / `demoNDIMock` rebuilt from the `demo` document
%   +migrators_j/private/jDemoFold made of it.
%
%   [V1, SPEC] = demoInverse(BODIES, V1CLASS). BODIES is the one `demo`
%   document (id preserved): base and edges are the v1 ones with v1_to_v2's
%   outbound renames undone (private/undoOutbound); `files` is the v1 block,
%   kept. base.name is demo.name ('' without one, [demo keeps its name]).
%   demoNDI.value is demo.value; for demoNDIMock, mock.ismock is
%   demo.mock and the demoNDIMock block is empty, as the template has it.
%
%   Since [demo class retires; v1 demo deferred] (Jess Haley, 2026-12-11,
%   did-schema did_v2_go_forward_class_audit.md) the migrators carry these
%   documents whole as v1 (carry-210, carry-211) and the fold is removed; this
%   inverse stays for `demo` documents migrated before then.
%
%   See also did2.convert.roundtrip.demoNDI, did2.convert.roundtrip.demoNDIMock.

spec = emptySpec();
v1 = struct();
if ~(isscalar(bodies) && strcmp(classNameOf(bodies{1}), 'demo'))
    spec.unplaced{end+1} = sprintf('%d emitted document(s); the demo fold emits one demo', ...
        numel(bodies));
    return;
end
body = bodies{1};
if ~isfield(body, 'base') && isfield(body, 'id')
    % a FLAT demo (did-schema #414, [flat document layout is the target],
    % Jess Haley, 2026-11-30): the demo's own fields are its top-level ones
    % (ownBlockOf), and base is rebuilt from `id`, the creation timestamp and
    % the session edge (rebuildBase); any other top-level field is the
    % document's own leftover, read below as a block like a nested one's
    demo = ownBlockOf(body, 'demo');
    if ~isstruct(demo); demo = struct(); end
    rest = rmfield(body, intersect(fieldnames(body), [fieldnames(demo); ...
        {'id'; 'creation_timestamp'; 'document_creation_timestamp'}; ...
        did2.document.versionFieldNames()']));
    v1 = undoOutbound(rest);
    v1.base = rebuildBase(body);
else
    % a nested `demo` is a nested v2 document: not read ([no nested v2;
    % layout switch is temporary]: "no nested-v2 reader is kept";
    % did-schema#556)
    spec.unplaced{end+1} = 'the demo document is not flat (no nested v2 document is read)';
    return;
end
v1.document_class = struct('class_name', v1Class);
% [demo keeps its name] (Jess Haley, 2026-11-19): the v1 base.name is the
% demo's own name ('' when the demo has none)
if isfield(v1, 'base') && isstruct(v1.base)
    nm = '';
    if isfield(demo, 'name') && ~isempty(demo.name); nm = char(demo.name); end
    v1.base.name = nm;
end
v1.demoNDI = struct('value', []);
if isfield(demo, 'value'); v1.demoNDI.value = demo.value; end
if strcmp(v1Class, 'demoNDIMock')
    v1.demoNDIMock = struct();
    v1.mock = struct('ismock', []);
    if isfield(demo, 'mock'); v1.mock.ismock = double(demo.mock); end
end
fns = setdiff(fieldnames(v1), {'document_class', 'base', 'depends_on', 'files', ...
    'demoNDI', 'demoNDIMock', 'mock'});
for k = 1:numel(fns)
    if ~allEmpty(v1.(fns{k}))
        spec.unplaced{end+1} = sprintf('the demo document carries a %s block', fns{k});
    end
end
end
