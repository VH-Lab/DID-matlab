function out = stagedScope(cmd, arg)
%STAGEDSCOPE The staged terms and staged bindings validation accepts while a write is in progress.
%
%   S = did2.schema.stagedScope() returns the scope in force: a struct with
%     labels    cellstr: staged term labels. A term {node: "", name: <label>}
%               with one of these names is a STAGED term (did-schema
%               docs/plans/did_v2_writer_spec.md section 10), so a field
%               bound with node_form "curie" accepts it instead of raising
%               did2:validation:bindingNodeMalformed;
%     bindings  struct array, one per staged binding: `variable` ({node,
%               name}; node '' for a staged variable) and `units` (a cell
%               array of {node, name}): source units a staged binding adds,
%               which did2.schema.unitInSet accepts for that variable;
%     values    a cell array of {node, name}: values staged bindings add to
%               fixed lists (a relation's name, an entity's type, a
%               variable's listed values: [adding a value to a fixed list is
%               a widening], Jess Haley, 2026-12-21), which a fixed list
%               (checkBinding's `values`, did2.schema.valueInSet) accepts.
%   PREV = did2.schema.stagedScope('-set', S) sets it and returns the
%   previous scope, so the caller can restore it (onCleanup).
%   did2.schema.stagedScope('-clear') empties it.
%
%   The scope is empty unless a writer sets it: did2.database.sqlitedb's
%   commitBatch sets it, while it validates, to its staged-term and
%   staged-binding lists plus what the batch stages, and the NDI v2 writer
%   sets it while did2.build builds a row that uses a staged term. Outside
%   a write, a nodeless term in a node_form "curie" field is malformed, as
%   before. Built for Jess Haley's decisions of 2026-12-21 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): [any field can take a
%   suggested term], [a staged variable stages its binding], [bindings can
%   be staged] and [adding a value to a fixed list is a widening]. The
%   writer checks each value against its own field's list; the scope's
%   `values` are accepted by any fixed list while the write runs.
%
%   See also did2.schema.unitInSet, did2.database.sqlitedb.commitBatch.

arguments
    cmd {mustBeText} = ''
    arg = []
end

persistent scope
if isempty(scope)
    scope = emptyScope();
end
switch char(cmd)
    case ''
        out = scope;
    case '-set'
        out = scope;
        scope = normalised(arg);
    case '-clear'
        out = scope;
        scope = emptyScope();
    otherwise
        error('did2:schema:badOption', 'stagedScope: unknown command "%s".', char(cmd));
end
end

function s = emptyScope()
s = struct('labels', {{}}, 'bindings', struct('variable', {}, 'units', {}), 'values', {{}});
end

function s = normalised(a)
s = emptyScope();
if isempty(a) || ~isstruct(a)
    return;
end
if isfield(a, 'labels') && ~isempty(a.labels)
    s.labels = reshape(cellfun(@(x) strtrim(char(x)), cellstr(a.labels), 'UniformOutput', false), 1, []);
end
if isfield(a, 'bindings') && ~isempty(a.bindings)
    b = a.bindings;
    if iscell(b)
        b = [b{:}];
    end
    for k = 1:numel(b)
        u = {};
        if isfield(b(k), 'units') && ~isempty(b(k).units)
            u = b(k).units;
            if isstruct(u)
                u = num2cell(u);
            end
        end
        s.bindings(end+1) = struct('variable', b(k).variable, 'units', {reshape(u, 1, [])});
    end
end
if isfield(a, 'values') && ~isempty(a.values)
    v = a.values;
    if isstruct(v)
        v = num2cell(v);
    end
    s.values = reshape(v, 1, []);
end
end
