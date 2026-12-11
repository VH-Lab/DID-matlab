function [v1, entries, spec, steps] = methodDocParts(bodies, v1Class, edgeNames, ctx)
%METHODDOCPARTS The parts of a v1 settings document that
%   +migrators_j/private/jMethodParameters folded into one `method` document
%   and the `software` entity its `app` block names.
%
%   [V1, ENTRIES, SPEC] = methodDocParts(BODIES, V1CLASS, EDGENAMES). BODIES
%   is what the migration emitted: the `method` (base.id preserved), and, when
%   the v1 `app` block named the software, its `software` entity and the
%   entity's version assertion. V1 comes back with:
%     document_class.class_name  V1CLASS
%     base                       the method's id, session and timestamp; NAME
%                                the method's `name` (jMethodParameters keeps
%                                base.name there)
%     app                        name, version, url from the software entity
%                                (its name, its version assertion, its first
%                                global identifier), when there is one; the
%                                run's os and interpreter fields are empty (a
%                                document stating them is carried, carry-002
%                                to carry-005)
%     depends_on                 the method's edges, renamed back by EDGENAMES
%                                (a struct: v2 edge name -> v1 edge name, e.g.
%                                entity_id -> element_id)
%   ENTRIES is the cell of the method's parameter entries, for the caller to
%   map back (the bound variables, the bag, a parked epoch string). SPEC holds
%   what could not be placed.
%
%   A MULTI-STEP RUN ([multi-step methods are pipelines], Decided by Jess
%   Haley, 2026-12-01, did-schema did_v2_go_forward_class_audit.md): when
%   BODIES hold a pipeline (an `entity` of type Group that the methods are
%   `member of`, ordered from 0; +migrators_j/private/jMethodSteps), the
%   settings method is the member with no `term`, the group keeps the v1 id
%   ([the pipeline carries the v1 id], Jess Haley, 2026-12-02; V1.base.id is
%   the group's, STEPS.group_id) and STEPS returns the others, STEPS.before and STEPS.after (cells of
%   method bodies, in order); the group, the relations and the step methods
%   are placed. Without a pipeline STEPS holds two empty cells. A pipeline
%   that is not that shape (no blank-term member, two, an order gap, a member
%   that is not a method of BODIES) is unplaced.
%
%   THE EPOCH ([parked epochid is a link, not a term], Decided by Jess Haley,
%   2026-12-01): a method with an `epoch_id` edge (the epoch pass stamped it)
%   gets V1.epochid.epochid, the local_identifier of the epoch entity the
%   edge names, read from BODIES or from CTX, the whole batch
%   (did2.convert.roundtrip.check); an epoch neither holds is unplaced.
%
%   See also did2.convert.roundtrip.sorting_parameters,
%            did2.convert.roundtrip.spike_extraction_parameters.

if nargin < 4
    ctx = [];
end
spec = emptySpec();
v1 = struct();
entries = {};
steps = struct('before', {{}}, 'after', {{}}, 'group_id', '');
n = numel(bodies);
used = false(1, n);
[mk, steps, used, spec] = pipelineRoles(bodies, used, spec);
if isempty(mk)
    for k = 1:n
        if ~used(k) && strcmp(classNameOf(bodies{k}), 'method')
            mk = k;
            break;
        end
    end
end
if isempty(mk)
    spec.unplaced{end+1} = 'no method was emitted';
    return;
end
m = bodies{mk};
used(mk) = true;
epochIds = edgeIds(m, 'epoch_id');
epochString = '';
if ~isempty(epochIds)
    hit = 0;
    for k = 1:n
        if ~used(k) && strcmp(char(getIn(did2.document.blockOf(bodies{k}, 'base'), 'id')), epochIds{1})
            hit = k;
        end
    end
    if hit > 0
        e = bodies{hit};
        used(hit) = true;
    else
        e = ctxDoc(ctx, epochIds{1});
    end
    [lid, ok] = getIn(did2.document.blockOf(e, 'entity'), 'local_identifier');
    if ~isempty(e) && ok
        epochString = char(lid);
    else
        spec.unplaced{end+1} = sprintf('the epoch %s the method names is not in the batch', epochIds{1});
    end
end
base = rebuildBase(m);
swIds = edgeIds(m, 'software_id');
app = [];
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'entity'); continue; end
    b = bodies{k};
    if isscalar(swIds) && strcmp(char(getIn(did2.document.blockOf(b, 'base'), 'id')), swIds{1})
        app = struct('name', fieldText(did2.document.blockOf(b, 'entity'), 'name'), 'version', '', 'url', '', ...
            'os', '', 'os_version', '', 'interpreter', '', 'interpreter_version', '');
        g = getRenamed(did2.document.blockOf(b, 'entity'), 'global_identifier');
        if iscell(g) && ~isempty(g); g = g{1}; end
        if ischar(g) || (isstring(g) && isscalar(g)); app.url = char(g); end
        used(k) = true;
    end
end
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'assertion') || isempty(app); continue; end
    b = bodies{k};
    [~, variable] = termParts(getIn(did2.document.blockOf(b, 'statement'), 'variable'));
    if strcmpi(variable, 'version number') && isequal(edgeIds(b, 'entity_id'), swIds)
        app.version = char(getIn(kindCellOf(b, 'text'), 'text'));
        used(k) = true;
    end
end
if ~isempty(app) && isscalar(swIds) && isempty(app.version) && isempty(app.url)
    % [software components are named as their repo calls them] (Decided by
    % Jess Haley, 2026-12-11): a component's version and url are its program's
    [nm, ver, url, used, isPart] = softwareProgram(bodies, used, swIds{1}, app.name);
    if isPart
        app.name = nm;
        app.version = ver;
        app.url = url;
    end
end
if ~isempty(swIds) && isempty(app)
    spec.unplaced{end+1} = 'the software the method names was not emitted';
end
for k = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a %s', ...
        k, classNameOf(bodies{k}), v1Class);
end

v1.document_class = struct('class_name', v1Class);
deps = struct('name', {}, 'value', {});
v2Names = fieldnames(edgeNames);
for j = 1:numel(v2Names)
    ids = edgeIds(m, v2Names{j});
    for i = 1:numel(ids)
        deps(end+1) = struct('name', edgeNames.(v2Names{j}), 'value', ids{i}); %#ok<AGROW>
    end
end
known = [v2Names(:)', {'software_id', 'session_id', 'epoch_id'}];
d = did2.convert.v1read.readDependsOn(m);
for i = 1:numel(d)
    if ~any(strcmp(d(i).name, known)) && ~isempty(d(i).document_id)
        spec.unplaced{end+1} = sprintf('the method''s %s edge has no v1 place', d(i).name);
    end
end
if ~isempty(deps)
    v1.depends_on = deps;
end
if ~isempty(steps.group_id)
    % [the pipeline carries the v1 id] (Jess Haley, 2026-12-02)
    base.id = steps.group_id;
end
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'name', fieldText(did2.document.blockOf(m, 'method'), 'name'), 'datestamp', base.datestamp);
if ~isempty(app)
    v1.app = app;
end
if ~isempty(epochIds)
    v1.epochid = struct('epochid', epochString);
end
entries = asCell(getIn(did2.document.blockOf(m, 'method'), 'parameters'));
end

function [mk, steps, used, spec] = pipelineRoles(bodies, used, spec)
%PIPELINEROLES The settings method and the other steps of a pipeline in BODIES.
mk = [];
steps = struct('before', {{}}, 'after', {{}}, 'group_id', '');
n = numel(bodies);
groupK = [];
for k = 1:n
    if isEntityOfType(bodies{k}, 'group')
        groupK(end+1) = k; %#ok<AGROW>
    end
end
if isempty(groupK)
    return;
end
if ~isscalar(groupK)
    spec.unplaced{end+1} = sprintf('%d pipeline groups, not one', numel(groupK));
    return;
end
gid = char(getIn(did2.document.blockOf(bodies{groupK}, 'base'), 'id'));
memberK = [];
orders = [];
relK = [];
for k = 1:n
    b = bodies{k};
    if ~strcmp(classNameOf(b), 'directed_relation') || ~isequal(edgeIds(b, 'parent_id'), {gid})
        continue;
    end
    child = edgeIds(b, 'child_id');
    c = [];
    for j = 1:n
        if isscalar(child) && strcmp(classNameOf(bodies{j}), 'method') ...
                && strcmp(char(getIn(did2.document.blockOf(bodies{j}, 'base'), 'id')), child{1})
            c = j;
        end
    end
    o = getIn(did2.document.blockOf(b, 'directed_relation'), 'order');
    if isempty(c) || ~isnumeric(o) || ~isscalar(o)
        spec.unplaced{end+1} = sprintf('pipeline relation %s names no ordered method member', ...
            char(getIn(did2.document.blockOf(b, 'base'), 'id')));
        continue;
    end
    memberK(end+1) = c; %#ok<AGROW>
    orders(end+1) = double(o); %#ok<AGROW>
    relK(end+1) = k; %#ok<AGROW>
end
[orders, ix] = sort(orders);
memberK = memberK(ix);
if numel(memberK) < 2 || ~isequal(orders, 0:numel(orders) - 1)
    spec.unplaced{end+1} = sprintf('the pipeline''s members are ordered [%s], not 0..N-1 with N >= 2', ...
        num2str(orders));
    return;
end
blank = false(1, numel(memberK));
for j = 1:numel(memberK)
    [node, name] = termParts(getIn(did2.document.blockOf(bodies{memberK(j)}, 'method'), 'term'));
    blank(j) = isempty(node) && isempty(name);
end
if nnz(blank) ~= 1
    spec.unplaced{end+1} = sprintf('%d pipeline members have no term, not one (the settings method)', nnz(blank));
    return;
end
at = find(blank);
mk = memberK(at);
steps.before = bodies(memberK(1:at - 1));
steps.after = bodies(memberK(at + 1:end));
steps.group_id = gid;
used([groupK, relK, memberK]) = true;
end
