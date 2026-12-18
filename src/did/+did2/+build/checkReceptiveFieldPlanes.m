function checkReceptiveFieldPlanes(statement, bodies)
%CHECKRECEPTIVEFIELDPLANES A receptive field calculation states one declared
%   result plane, over the declared axes.
%
%   did2.build.checkReceptiveFieldPlanes(STATEMENT) raises
%   did2:build:ruleViolated unless the receptive_field_calculation STATEMENT
%     * has as its `variable` one of the two result planes: wikidata:Q7577165
%       "spike-triggered average" or EMPTY:0000448 "null cumulative
%       probability" ([hartley plane terms], Jess Haley, 2026-11-18), and
%     * keeps its value in data bodies (`external` true, or `data_body` true
%       on a document written before [data_body flag is external]).
%
%   did2.build.checkReceptiveFieldPlanes(STATEMENT, BODIES) also checks the
%   `sampled_body` documents of BODIES (a cell of documents) whose `owner_id`
%   names STATEMENT. Its plane is the one among them whose `dimensions` are,
%   in array order, NCIT:C44478 "Y-Coordinate" (the stimulus grid rows),
%   NCIT:C44477 "X-Coordinate" (the columns) and AFO:AFR_0001625 "delay"
%   ([term picks batch 1] (3) and batch 2, Jess Haley, 2026-11-03): exactly
%   one such body, and no owned body with any of those three axes in another
%   arrangement. The other bodies the spike-triggered average owns (the
%   per-frame hartley numbers along `frame`, the windowed spike times) use
%   none of the three axes and are not its plane.
%
%   This is the did-schema rule `receptive_field_planes` on
%   receptive_field_calculation (Decided by Jess Haley, 2026-12-16 [receptive
%   field result declared]: "`receptive_field_calculation` declares its two
%   result planes and their axes, as the other calculators declare theirs";
%   Waltham-Data-Science/did-schema#591; the rule NAME is the builder's).
%   checkRules runs the STATEMENT half for every document whose class declares
%   the rule; the body half needs the bodies, which did2.build never has at
%   hand, so a caller holding both (did2.convert.migrators_j.hartley_calc)
%   runs it. A term is compared by node; a term with no node by its label.
%
%   See also did2.build.checkDoseIngredients, did2.build.sampledBody.

arguments
    statement
    bodies = {}
end

statement = asStruct(statement);
sid = char(did2.document.idOf(statement));
where = sprintf('receptive_field_calculation %s', sid);

% ---- the statement: one of the two planes, its value in bodies ------------
v = [];
if isfield(statement, 'variable')
    v = statement.variable;
end
planes = PLANES();
if ~matchesAny(v, planes)
    violated(where, sprintf( ...
        ['its `variable` is "%s"; a receptive field calculation states one of ' ...
         'its two result planes: %s.'], termKey(v), listed(planes)));
end
if ~isTrue(fieldOr(statement, 'external')) && ~isTrue(fieldOr(statement, 'data_body'))
    violated(where, ['its value is a plane of the response volume, kept in a ' ...
        '`sampled_body` (`external` true); this document''s value is not in bodies.']);
end
if nargin < 2
    return;
end

% ---- the bodies it owns: one plane each, over Y, X and delay ---------------
if ~iscell(bodies)
    bodies = num2cell(bodies);
end
want = AXES();
planes = 0;
for k = 1:numel(bodies)
    b = asStruct(bodies{k});
    if ~isstruct(b) || ~isfield(b, 'document_class') ...
            || ~strcmp(char(b.document_class.class_name), 'sampled_body') ...
            || ~any(strcmp(edgeIds(b, 'owner_id'), sid))
        continue;
    end
    dims = [];
    if isfield(b, 'dimensions')
        dims = b.dimensions;
    end
    if iscell(dims)
        dims = [dims{:}];
    end
    if ~isstruct(dims) || isempty(dims) || ~isfield(dims, 'term')
        continue;
    end
    usesPlaneAxis = false;
    for j = 1:numel(dims)
        usesPlaneAxis = usesPlaneAxis || matchesAny(dims(j).term, want);
    end
    if ~usesPlaneAxis
        continue;   % not a plane (the hartley numbers, the spike times)
    end
    planes = planes + 1;
    bw = sprintf('%s, sampled_body %s', where, char(did2.document.idOf(b)));
    got = arrayfun(@(d) termKey(d.term), dims, 'UniformOutput', false);
    ok = numel(dims) == numel(want);
    for j = 1:min(numel(dims), numel(want))
        ok = ok && matchesAny(dims(j).term, want(j));
    end
    if ~ok
        violated(bw, sprintf('its dimensions are %s; a plane''s are, in array order, %s.', ...
            strjoin(strcat('"', got, '"'), ', '), listed(want)));
    end
end
if planes ~= 1
    violated(where, sprintf( ...
        'it owns %d plane body(ies) among the documents given; it states exactly one plane.', planes));
end
end

function t = PLANES()
t = struct('node', {'wikidata:Q7577165', 'EMPTY:0000448'}, ...
    'name', {'spike-triggered average', 'null cumulative probability'});
end

function t = AXES()
t = struct('node', {'NCIT:C44478', 'NCIT:C44477', 'AFO:AFR_0001625'}, ...
    'name', {'Y-Coordinate', 'X-Coordinate', 'delay'});
end

function tf = matchesAny(term, allowed)
tf = false;
if ~isstruct(term) || ~isscalar(term)
    return;
end
node = '';
if isfield(term, 'node') && ~isempty(term.node)
    node = char(term.node);
end
if ~isempty(node)
    tf = any(strcmpi(node, {allowed.node}));
    return;
end
if isfield(term, 'name') && ~isempty(term.name)
    tf = any(strcmpi(strtrim(char(term.name)), {allowed.name}));
end
end

function s = listed(terms)
parts = arrayfun(@(t) sprintf('%s "%s"', t.node, t.name), terms, 'UniformOutput', false);
s = strjoin(parts, ', ');
end

function s = termKey(term)
s = '';
if isstruct(term) && isscalar(term)
    if isfield(term, 'node') && ~isempty(term.node)
        s = char(term.node);
    end
    if isfield(term, 'name') && ~isempty(term.name)
        s = strtrim([s ' ' char(term.name)]);
    end
end
end

function v = fieldOr(s, name)
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function tf = isTrue(v)
tf = (islogical(v) || isnumeric(v)) && ~isempty(v) && all(v(:));
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

function ids = edgeIds(doc, name)
ids = {};
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
deps = doc.depends_on;
if ~iscell(deps)
    deps = num2cell(deps);
end
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        ids{end+1} = char(d.document_id); %#ok<AGROW>
    elseif isfield(d, 'value') && ~isempty(d.value)
        ids{end+1} = char(d.value); %#ok<AGROW>
    end
end
end

function violated(where, message)
error('did2:build:ruleViolated', 'receptive_field_planes (%s): %s', where, message);
end
